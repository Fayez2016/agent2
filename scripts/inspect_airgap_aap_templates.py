#!/usr/bin/env python3
"""
Inspect AAP Job Templates and Workflow Templates directly from inside deepagent-service container.
Usage: podman exec -i deepagent-service python3 - < scripts/inspect_airgap_aap_templates.py
"""
import os, sys, json, requests, urllib3, psycopg2

urllib3.disable_warnings(urllib3.exceptions.InsecureRequestWarning)

conn = psycopg2.connect(
    host="127.0.0.1", port=5432, user="hermes",
    password=os.getenv("PGPASSWORD", "secret456"), dbname="hitl",
    connect_timeout=3
)
cur = conn.cursor()
cur.execute("SELECT key, value FROM system_settings WHERE key IN ('aap_host', 'aap_token');")
rows = dict(cur.fetchall())
host = rows.get('aap_host') or '127.0.0.1:5000'
token = rows.get('aap_token') or 'mock-token'
cur.close()
conn.close()

clean_host = host.replace("https://", "").replace("http://", "").strip().rstrip("/")
proto = "http" if ("localhost" in clean_host or "127.0.0.1" in clean_host or "aap-server" in clean_host) else "https"
headers = {"Authorization": f"Bearer {token}"}

print(f"Connecting to AAP Host: {host} (Protocol: {proto})")

for api_suffix in ["/api/controller/v2", "/api/v2"]:
    base = f"{proto}://{clean_host}{api_suffix}"
    print(f"\n========================================================")
    print(f" Checking Base URL: {base}")
    print(f"========================================================")
    
    # 1. Job Templates
    try:
        r = requests.get(f"{base}/job_templates/?page_size=200", headers=headers, verify=False, timeout=8)
        print(f"  • /job_templates/ HTTP Status: {r.status_code}")
        if r.status_code == 200:
            results = r.json().get("results", [])
            print(f"    Total Job Templates Found: {len(results)}")
            for item in results:
                print(f"    - ID {item['id']:<4} | Name: '{item['name']}'")
        else:
            print(f"    Error text: {r.text[:300]}")
    except Exception as e:
        print(f"    Connection Exception: {e}")

    # 2. Workflow Job Templates
    try:
        r = requests.get(f"{base}/workflow_job_templates/?page_size=200", headers=headers, verify=False, timeout=8)
        print(f"\n  • /workflow_job_templates/ HTTP Status: {r.status_code}")
        if r.status_code == 200:
            results = r.json().get("results", [])
            print(f"    Total Workflow Templates Found: {len(results)}")
            for item in results:
                print(f"    - WF-ID {item['id']:<4} | Name: '{item['name']}'")
        else:
            print(f"    Error text: {r.text[:300]}")
    except Exception as e:
        print(f"    Connection Exception: {e}")

