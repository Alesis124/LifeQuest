package es.alesis.lifequest

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import java.io.File
import java.io.FileInputStream
import java.nio.LongBuffer
import java.nio.channels.FileChannel
import kotlin.math.sqrt

/** Loaded only for meaning-based queries. Reused by the single assistant worker. */
class Embedding40(private val directory: File) {
    private val env by lazy { OrtEnvironment.getEnvironment() }
    private val weights by lazy {
        FileInputStream(File(directory, "semantica40.onnx")).use { stream ->
            stream.channel.map(FileChannel.MapMode.READ_ONLY, 0, stream.channel.size())
        }
    }
    private val session = lazy {
        OrtSession.SessionOptions().use { options ->
            options.setIntraOpNumThreads(2)
            options.setInterOpNumThreads(1)
            options.setOptimizationLevel(OrtSession.SessionOptions.OptLevel.BASIC_OPT)
            env.createSession(weights, options)
        }
    }
    fun release() { if (session.isInitialized()) session.value.close() }
    fun embed(ids: String): FloatArray {
        val tokens = ids.split(',').map { it.toLong() }.toLongArray()
        require(tokens.size in 2..128)
        val shape = longArrayOf(1L, tokens.size.toLong())
        val inputs = mutableMapOf<String, OnnxTensor>()
        try {
            for (name in session.value.inputNames) {
                val data = when(name) {
                    "input_ids" -> tokens
                    "attention_mask" -> LongArray(tokens.size) { 1L }
                    "token_type_ids" -> LongArray(tokens.size)
                    else -> throw IllegalArgumentException("Invalid input")
                }
                inputs[name] = OnnxTensor.createTensor(env, LongBuffer.wrap(data), shape)
            }
            session.value.run(inputs).use { result ->
                val values = (result.get(0) as OnnxTensor).floatBuffer
                require(values.remaining() == tokens.size * 384)
                val mean = FloatArray(384)
                repeat(tokens.size) { for (i in mean.indices) mean[i] += values.get() }
                val norm = sqrt(mean.sumOf { it.toDouble() * it }).toFloat().coerceAtLeast(1e-8f)
                for (i in mean.indices) mean[i] /= norm
                return mean
            }
        } finally { inputs.values.forEach { it.close() } }
    }
}
