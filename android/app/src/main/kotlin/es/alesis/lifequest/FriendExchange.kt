package es.alesis.lifequest

import java.net.DatagramSocket
import java.net.DatagramPacket
import java.net.Inet4Address
import java.net.InetAddress
import java.net.InterfaceAddress
import java.net.NetworkInterface
import java.net.SocketTimeoutException
import java.security.MessageDigest
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

/** Only answers a matching request on the current Wi-Fi LAN while the sender opts in.
 * The signed card is returned by unicast. The recipient validates it with LocalIdentity. */
class FriendExchange {
    private val port=43563
    private var listener: DatagramSocket?=null
    private fun wifi():InterfaceAddress =
        NetworkInterface.getNetworkInterfaces().toList()
            .filter { it.name.startsWith("wlan") && it.isUp }
            .flatMap { it.interfaceAddresses }
            .first { it.address is Inet4Address && it.broadcast!=null && it.networkPrefixLength in 8..30 }
    private fun local(net:InterfaceAddress, peer:InetAddress):Boolean {
        if(peer !is Inet4Address || peer==net.address || peer==net.broadcast || peer.isMulticastAddress)return false
        val a=net.address.address
        val b=peer.address
        for(i in 0 until net.networkPrefixLength.toInt()){
            if ((a[i/8].toInt() xor b[i/8].toInt()) and (128 shr (i%8)) !=0)return false
        }
        return true
    }
    private fun query(code:String):ByteArray {
        require(Regex("[A-Z0-9]{12}").matches(code))
        val digest=MessageDigest.getInstance("SHA-256").digest("LQ3:$code".toByteArray())
        return byteArrayOf(76,81,51)+digest
    }
    @Synchronized fun stop(){listener?.close();listener=null}
    @Synchronized fun offer(code:String, card:String){
        require(card.startsWith("LQ2.") && card.length<=2200)
        val net=wifi()
        val request=query(code)
        val response=card.toByteArray()
        stop()
        val socket=DatagramSocket(port)
        listener=socket
        thread(isDaemon=true,name="LifeQuest-QR") {
            try {
                socket.soTimeout=1000
                val end=System.nanoTime()+TimeUnit.MINUTES.toNanos(2)
                var last=0L
                while(!socket.isClosed && System.nanoTime()<end){
                    val packet=DatagramPacket(ByteArray(64),64)
                    try { socket.receive(packet) } catch (_:SocketTimeoutException){continue}
                    if(!local(net,packet.address) || packet.length!=request.size || !packet.data.copyOf(packet.length).contentEquals(request))continue
                    val now=System.nanoTime()
                    if(last!=0L && now-last<250_000_000L)continue
                    if(wifi().address!=net.address) break
                    last=now
                    socket.send(DatagramPacket(response,response.size,packet.address,packet.port))
                }
            }catch(_:Exception){ /* Closing the sheet or leaving Wi-Fi stops discovery. */ }
            finally{socket.close()}
        }
    }
    fun find(code:String): String? {
        val net=wifi()
        val request=query(code)
        DatagramSocket(0,net.address).use { socket ->
            socket.broadcast=true
            socket.soTimeout=850
            repeat(5) {
                socket.send(DatagramPacket(request,request.size,net.broadcast,port))
                val reply=DatagramPacket(ByteArray(2201),2201)
                try{socket.receive(reply)} catch (_:SocketTimeoutException){return@repeat}
                if(reply.port==port && local(net,reply.address) && reply.length<=2200){
                    val raw=String(reply.data,0,reply.length,Charsets.US_ASCII)
                    if(raw.startsWith("LQ2."))return raw
                }
            }
        }
        return null
    }
}
