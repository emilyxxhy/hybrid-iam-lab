#!/usr/bin/env python3
"""Give people an app role on the WordPress app, based on their synced AD group.

Entra ID Free can't assign a group to an app, so this assigns each member.
Dry run by default; add --apply to change anything. Safe to re-run. It also
removes these roles from people who left the group. Other assignments are kept.

Usage:  TENANT_ID=<tenant-id> python3 entra/assign-app-roles.py [--apply]
Needs:  az login to that tenant, with rights to manage the app.
"""
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid
from concurrent.futures import ThreadPoolExecutor

APP = "Lab WordPress"
# Highest role first: someone in both groups gets the first match.
ROLES = [("editor", "Editor", "G-Marketing"), ("subscriber", "Subscriber", "G-Interns")]
GRAPH = "https://graph.microsoft.com/v1.0"
APPLY = "--apply" in sys.argv

tenant = os.environ.get("TENANT_ID") or sys.exit("Set TENANT_ID first.")
token = subprocess.check_output(
    ["az", "account", "get-access-token", "--tenant", tenant, "--resource",
     "https://graph.microsoft.com", "--query", "accessToken", "-o", "tsv"], text=True).strip()


def call(method, url, body=None):
    url = url if url.startswith("https://") else GRAPH + url
    for attempt in range(6):
        req = urllib.request.Request(
            url, method=method, data=json.dumps(body).encode() if body is not None else None,
            headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json"})
        try:
            data = urllib.request.urlopen(req, timeout=30).read()
            return json.loads(data) if data else {}
        except urllib.error.HTTPError as err:
            if err.code in (429, 503) and attempt < 5:
                time.sleep(int(err.headers.get("Retry-After", 2 ** attempt)))
                continue
            sys.exit(f"{method} {url}: {err.code} {err.read().decode()[:400]}")


def every(url):
    items = []
    while url:
        page = call("GET", url)
        items += page["value"]
        url = page.get("@odata.nextLink")
    return items


def one(kind, name):
    found = every(f"/{kind}?$filter=" + urllib.parse.quote(f"displayName eq '{name}'"))
    if len(found) != 1:
        sys.exit(f"Expected one {kind} called {name}, found {len(found)}")
    return found[0]


app, sp = one("applications", APP), one("servicePrincipals", APP)
have = {r["value"]: r["id"] for r in app["appRoles"] if r["value"]}
missing = [r for r in ROLES if r[0] not in have]
print("App roles to add:", ", ".join(r[1] for r in missing) or "none")
if missing and APPLY:
    new = [{"id": str(uuid.uuid4()), "value": v, "displayName": n, "isEnabled": True,
            "allowedMemberTypes": ["User"], "description": f"WordPress {n}"} for v, n, _ in missing]
    call("PATCH", f"/applications/{app['id']}", {"appRoles": app["appRoles"] + new})
    have.update({r["value"]: r["id"] for r in new})
    for _ in range(20):  # the enterprise app picks up new roles a moment later
        if set(have.values()) <= {r["id"] for r in call("GET", f"/servicePrincipals/{sp['id']}")["appRoles"]}:
            break
        time.sleep(3)
    else:
        sys.exit("New roles haven't reached the enterprise app yet. Run again in a minute.")

want = {}
for value, name, group in ROLES:
    members = every(f"/groups/{one('groups', group)['id']}/members/microsoft.graph.user?$select=id&$top=999")
    for m in members:
        want.setdefault(m["id"], value)
    print(f"{group}: {len(members)} people -> {name}")

managed = {have[r[0]]: r[0] for r in ROLES if r[0] in have}
current = every(f"/servicePrincipals/{sp['id']}/appRoleAssignedTo?$top=999")
now = {(a["principalId"], managed[a["appRoleId"]]): a["id"] for a in current if a["appRoleId"] in managed}
add = [(p, r) for p, r in want.items() if (p, r) not in now]
drop = [i for key, i in now.items() if key not in want.items()]
print(f"Assignments: add {len(add)}, remove {len(drop)}, leave {len(current) - len(drop)}")
if not APPLY:
    print("DRY RUN: nothing changed. Add --apply.")
    sys.exit()

with ThreadPoolExecutor(4) as pool:
    # Remove first: if this stops halfway, people have too little access, not too much.
    list(pool.map(lambda i: call("DELETE", f"/servicePrincipals/{sp['id']}/appRoleAssignedTo/{i}"), drop))
    list(pool.map(lambda x: call("POST", f"/servicePrincipals/{sp['id']}/appRoleAssignedTo", {
        "principalId": x[0], "resourceId": sp["id"], "appRoleId": have[x[1]]}), add))
print("DONE")
