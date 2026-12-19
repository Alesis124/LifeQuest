"""Exercise the exact Android ZIP verifier on the host JDK. No device needed."""
import json
import pathlib
import subprocess
import sys
import tempfile

root = pathlib.Path(__file__).resolve().parents[1]
src = root / 'android/app/src/main'
manifest = json.loads((src / 'assets/paquete.json').read_text(encoding="utf-8"))
archive = pathlib.Path(sys.argv[1]).resolve()

def spec(e):
    return 'new DataInstaller.Spec(%dL,"%s")' % (e['size'],e['sha256'])

with tempfile.TemporaryDirectory() as tmp:
    path = pathlib.Path(tmp)
    test = path / 'Test.java'
    test.write_text('''
import es.alesis.lifequest.DataInstaller;
import java.io.*;
import java.util.*;
import java.util.zip.*;
public class Test {
    public static void main(String[] args) throws Exception {
        File zip=new File(args[0]);
        Map<String,DataInstaller.Spec> allowed=new HashMap<>();
        %s
        DataInstaller.Spec archive=%s;
        long[] installed=new long[1];
        DataInstaller.extract(zip,new File("good"),archive,allowed,n->installed[0]+=n);
        if(installed[0]!=%dL)throw new AssertionError();
        System.out.println("OK valid: "+installed[0]+" bytes, "+allowed.size()+" files");
        try{
            DataInstaller.extract(zip,new File("bad"),new DataInstaller.Spec(zip.length(),"bad"),allowed,n->{});
            throw new AssertionError();
        }catch(ZipException expected){System.out.println("OK unexpected hash refused");}
        try{
            DataInstaller.extract(zip,new File("unknown"),archive,new HashMap<>(),n->{});
            throw new AssertionError();
        }catch(ZipException expected){System.out.println("OK unexpected file refused");}
        try{
            allowed.put("%s",new DataInstaller.Spec(0,"bad"));
            DataInstaller.extract(zip,new File("large"),archive,allowed,n->{});
            throw new AssertionError();
        }catch(ZipException expected){System.out.println("OK oversized entry refused");}
    }
}
''' % ('\n'.join('allowed.put("%s",%s);' % (f['name'],spec(f)) for f in manifest['files']),
          spec(manifest),manifest['installed'],manifest['files'][0]['name']),encoding='utf-8')
    subprocess.run(['javac','-d',tmp,str(src/'kotlin/es/alesis/lifequest/DataInstaller.java'),str(test)],check=True)
    subprocess.run(['java','-cp',tmp,'Test',str(archive)],cwd=tmp,check=True)

