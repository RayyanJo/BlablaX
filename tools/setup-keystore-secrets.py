#!/usr/bin/env python3
"""Generate the BlablaX release keystore ONCE and store it as GitHub secrets.

- Generates a fresh RSA-2048 keystore (alias `blablax`, validity 10000
  days) at /tmp/blablax-release.keystore with a strong random password.
- Stores 4 repo secrets (ANDROID_KEYSTORE_BASE64, ANDROID_KEYSTORE_PASSWORD,
  ANDROID_KEY_PASSWORD, ANDROID_KEY_ALIAS) via the GitHub API, sealing each
  value with the repo's libsodium public key.
- Prints ONLY the SHA-1 fingerprint and confirmations. Passwords and the
  base64 keystore are NEVER printed, logged, or written to any file.

NOTE (2026-12-02): keytool's default keystore type is PKCS12, and PKCS12
does NOT support different store and key passwords — keytool warns
"Different store and key passwords not supported for PKCS12 KeyStores.
Ignoring user-specified -keypass value" and encrypts the key with the
STORE password. An earlier version of this script generated two different
passwords and stored the key one separately, which broke the CI release
build ("Given final block not properly padded"). So ONE password is used
for both store and key, and the script now PROVES the key can be decrypted
with it (jarsigner on a dummy jar) before storing anything — keytool -list
alone only checks the store password.
"""
import base64
import json
import secrets
import subprocess
import sys

sys.path.insert(0, "/tmp/pylibs")
from nacl.public import PublicKey, SealedBox

KEYTOOL = "/home/hatch/jdk17/bin/keytool"
JARSIGNER = "/home/hatch/jdk17/bin/jarsigner"
JAR = "/home/hatch/jdk17/bin/jar"
KEYSTORE = "/tmp/blablax-release.keystore"
ALIAS = "blablax"
GH = "/home/hatch/workspace/custom-connectors/custom.github/bin/github_api.py"
REPO = "RayyanJo/BlablaX"


def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, check=True, **kw)


def gh(method, path, body=None):
    cmd = ["python3", GH, method, path]
    if body is not None:
        cmd.append(json.dumps(body))
    out = run(cmd)
    return json.loads(out.stdout) if out.stdout.strip() else {}


def main():
    # ONE password for store and key (see the module docstring: PKCS12
    # ignores a separate -keypass value).
    password = secrets.token_urlsafe(24)
    # Fresh keystore (delete a stale one from an earlier aborted run).
    run(["rm", "-f", KEYSTORE])
    run([
        KEYTOOL, "-genkeypair", "-v",
        "-keystore", KEYSTORE, "-alias", ALIAS,
        "-keyalg", "RSA", "-keysize", "2048", "-validity", "10000",
        "-storepass", password, "-keypass", password,
        "-dname", "CN=BlablaX, OU=BlablaX, O=BlablaX, L=Amman, ST=Amman, C=JO",
    ])
    listing = run([KEYTOOL, "-list", "-v", "-keystore", KEYSTORE,
                   "-storepass", password]).stdout
    sha1 = None
    for line in listing.splitlines():
        if "SHA1:" in line:
            sha1 = line.split("SHA1:")[1].strip()
    if not sha1:
        print("ERROR: could not read SHA-1 from keytool output", file=sys.stderr)
        sys.exit(1)
    # Prove the private key can be decrypted with the stored password.
    # (keytool -list only checks the store password; a wrong key password
    # only surfaces at build time.) jarsigner exercises the key entry.
    dummy_txt = "/tmp/blablax-dummy.txt"
    dummy_jar = "/tmp/blablax-dummy.jar"
    signed_jar = "/tmp/blablax-dummy-signed.jar"
    try:
        run(["rm", "-f", dummy_jar, signed_jar])
        with open(dummy_txt, "w") as f:
            f.write("blablax signing check\n")
        run([JAR, "cf", dummy_jar, "-C", "/tmp", "blablax-dummy.txt"])
        run([JARSIGNER, "-keystore", KEYSTORE,
             "-storepass", password, "-keypass", password,
             "-signedjar", signed_jar, dummy_jar, ALIAS])
        run([JARSIGNER, "-verify", signed_jar])
        print("key check: jarsigner verified the key entry with the stored password")
    finally:
        run(["rm", "-f", dummy_txt, dummy_jar, signed_jar])
    with open(KEYSTORE, "rb") as f:
        keystore_b64 = base64.b64encode(f.read()).decode()

    pub = gh("GET", f"/repos/{REPO}/actions/secrets/public-key")
    public_key = PublicKey(base64.b64decode(pub["key"]))
    key_id = pub["key_id"]

    def seal(value: str) -> str:
        return base64.b64encode(SealedBox(public_key).encrypt(value.encode())).decode()

    secrets_to_store = {
        "ANDROID_KEYSTORE_BASE64": keystore_b64,
        "ANDROID_KEYSTORE_PASSWORD": password,
        "ANDROID_KEY_PASSWORD": password,
        "ANDROID_KEY_ALIAS": ALIAS,
    }
    for name, value in secrets_to_store.items():
        gh("PUT", f"/repos/{REPO}/actions/secrets/{name}",
           {"encrypted_value": seal(value), "key_id": key_id})
        print(f"secret stored: {name}")
    print(f"keystore: {KEYSTORE} (alias {ALIAS}, RSA 2048, 10000 days)")
    print(f"SHA-1 fingerprint: {sha1}")


if __name__ == "__main__":
    main()
