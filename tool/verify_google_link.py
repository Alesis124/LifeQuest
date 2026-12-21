"""Non-interactive test of the email/provider link. Only the local Auth emulator."""
import json
import os
from urllib.parse import urlencode

import httpx

if os.getenv("FIREBASE_AUTH_EMULATOR_HOST") != "127.0.0.1:9099" or os.getenv("FIREBASE_PROJECT_ID") != "demo-lifequest":
    raise RuntimeError("Run with Firebase Auth Emulator and demo-lifequest")

email = "google-user@example.invalid"
password = "only-the-emulator-98"
profile = {"sub": "lifequest-demo-098", "email": email, "email_verified": True,
           "iss": "https://accounts.google.com", "name":"Test account"}

with httpx.Client(trust_env=False, timeout=10) as client:
    def auth(op, **body):
        res = client.post("http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:"+op+"?key=demo-key",json=body)
        res.raise_for_status()
        return res.json()

    def account(session):
        headers={"Authorization":"Bearer "+session["idToken"]}
        response=client.get("http://127.0.0.1:18098/profile",headers=headers)
        response.raise_for_status()
        return response.json()

    google=auth("signInWithIdp", requestUri="http://localhost", returnSecureToken=True,
                postBody=urlencode({"providerId":"google.com","id_token":json.dumps(profile)}))
    before = account(google)
    linked=auth("update",idToken=google["idToken"],email=email,password=password,returnSecureToken=True)
    windows=auth("signInWithPassword",email=email,password=password,returnSecureToken=True)
    assert google["localId"]==linked["localId"]==windows["localId"]
    assert before==account(windows)
    providers=auth("lookup",idToken=windows["idToken"])["users"][0]["providerUserInfo"]
    assert {"google.com","password"} <= {x["providerId"] for x in providers}
    print("Google simulado y contraseña vinculada mantienen UID, perfil y código de amistad.")
