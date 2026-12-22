package es.alesis.lifequest;

import java.io.*;
import java.util.*;
import java.util.zip.*;
import java.security.*;

/** Use only metadata from the app or the configured release feed, never the ZIP. */
public final class DataInstaller {
    public static final class Spec {
        final long size;
        final String hash;
        public Spec(long size, String hash) { this.size=size; this.hash=hash; }
    }
    public interface Progress { void bytes(long n) throws IOException; }
    static String hex(byte[] data) {
        StringBuilder s = new StringBuilder();
        for(byte b:data) s.append(Integer.toHexString((b&255)|256).substring(1));
        return s.toString();
    }
    static void verifiedCopy(InputStream input, OutputStream output, Spec spec, Progress callback)
        throws IOException, NoSuchAlgorithmException {
        MessageDigest d=MessageDigest.getInstance("SHA-256");
        byte[] buffer=new byte[65536];
        long count=0;
        for(int n; (n=input.read(buffer))!=-1;) {
            if ((count+=n)>spec.size) throw new ZipException("Too long");
            d.update(buffer,0,n);
            if(output!=null) output.write(buffer,0,n);
            callback.bytes(n);
        }
        if(count!=spec.size || !hex(d.digest()).equals(spec.hash)) throw new ZipException("Integrity");
    }
    public static void extract(File zip, File stage, Spec archive, Map<String,Spec> allow,
                                Progress progress) throws IOException, NoSuchAlgorithmException {
        try(InputStream input=new BufferedInputStream(new FileInputStream(zip))) {
            verifiedCopy(input,null,archive,n->progress.bytes(0));
        }
        if(!stage.mkdir()) throw new IOException("Staging");
        Set<String> missing=new HashSet<>(allow.keySet());
        try(ZipInputStream in=new ZipInputStream(new BufferedInputStream(new FileInputStream(zip)))) {
            for(ZipEntry e; (e=in.getNextEntry())!=null;) {
                String name=e.getName();
                if(!name.matches("[a-zA-Z0-9][a-zA-Z0-9._-]*") || e.isDirectory()
                    || !missing.remove(name)) throw new ZipException("Unexpected file");
                try(OutputStream out=new BufferedOutputStream(new FileOutputStream(new File(stage,name)))) {
                    verifiedCopy(in,out,allow.get(name),progress);
                }
                in.closeEntry();
            }
        }
        if(!missing.isEmpty()) throw new ZipException("Incomplete");
    }
}
