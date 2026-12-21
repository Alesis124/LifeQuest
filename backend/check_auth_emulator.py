"""Integration with two installations using only the local Firebase emulator."""
import os, tempfile,sys
from pathlib import Path
assert os.environ.get('FIREBASE_AUTH_EMULATOR_HOST')=='127.0.0.1:9099'
assert os.environ.get('FIREBASE_PROJECT_ID')=='demo-lifequest'
import httpx
from fastapi.testclient import TestClient
import main

def auth(method, email):
    response=httpx.post('http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:'+method+'?key=demo-key', json={'email': email+'@example.invalid','password':'emulator-test-only-0001','returnSecureToken':True},trust_env=False)
    assert response.status_code==200, response.status_code
    return {'Authorization':'Bearer '+response.json()['idToken']}

def check():
    with tempfile.TemporaryDirectory() as d:
        main.DB=str(Path(d)/'testing.sqlite')
        c=TestClient(main.app)
        def call(h,m,path,body=None):
            r=c.request(m,path,headers=h,json=body)
            if r.status_code!=200:raise AssertionError((path,r.status_code,r.text[:130]))
            return r.json()
        get=lambda h,path:call(h,'GET',path)
        put=lambda h,path,body:call(h,'PUT',path,body)
        post=lambda h,path,body:call(h,'POST',path,body)
        assert c.get('/state').status_code==401
        a=auth('signUp','alex')
        b=auth('signInWithPassword','alex')
        other=auth('signUp','luna')
        assert get(a,'/profile')['code']==get(b,'/profile')['code']
        put(a,'/profile',{'name':'alex_lq'})
        put(other,'/profile',{'name':'luna_lq'})
        assert get(b,'/profile')['name']=='alex_lq'
        print('Firebase emulator account and UID isolation OK')
        v=get(a,'/state')
        assert v['revision']==0
        v['state']={'quests':[{'id':'one','title':'Cuidar el jardin','start':'2026-12-01','frequency':'repeat','items':['Regar','Abonar']},{'id':'two','title':'Ejercicio','start':'2026-12-20'}],'completions':{},'checks':{},'notes':[]}
        put(a,'/state',v)
        v=get(b,'/state')
        assert len(v['state']['quests'])==2 and v['state']['completions']=={}
        key='one@2026-12-20'
        v['state']['checks'][key]=[0,1]
        v['state']['completions'][key]={'date':'2026-12-20','xp':25}
        put(b,'/state',v)
        v=get(a,'/state')
        assert len(v['state']['completions'])==1 and v['state']['checks'][key]==[0,1]
        del v['state']['completions'][key]
        put(a,'/state',v)
        assert get(b,'/state')['state']['completions']=={}
        print('Device A → B → A → B. Repetition, subtasks, completion and undo OK')
        assert get(other,'/state')['state'] is None
        with main.db() as db:
            db.execute("UPDATE profiles SET code='01234ABCDE' WHERE name='luna_lq'")
        code=get(other,'/profile')['code']
        assert code=='L001234ABCDE'
        assert len(get(a,'/ranking?period=day'))==1
        assert get(a,'/seasons/awards')==[] and get(a,'/seasons/history')==[]
        post(a,'/friends/request',{'name':code[2:]})
        post(other,'/friends/accept',{'name':'alex_lq'})
        assert get(b,'/friends')[0]['accepted']==1
        assert get(other,'/state')['state'] is None
        assert len(get(a,'/ranking?period=day'))==1
        put(other,'/visibility',{'visible':True})
        for window in ('day','week','month','season'):
            assert len(get(a,'/ranking?period='+window))==2
        put(other,'/visibility',{'visible':False})
        assert len(get(a,'/ranking?period=day'))==1
        print('10/12 character codes, privacy and four time windows OK')
        s1=get(a,'/state')
        s2=get(b,'/state')
        s1['state']['completions'][key]={'date':'2026-12-20','xp':25}
        s2['state']['completions']['two@2026-12-20']={'date':'2026-12-20','xp':20}
        put(a,'/state',s1)
        put(b,'/state',s2)
        assert len(get(a,'/state')['state']['completions'])==2
        print('Concurrent independent completions preserved OK')
if __name__=='__main__':check()
