#!/usr/bin/env python3
"""
Quick utility to inspect AAP job templates and workflow job templates
using the active credentials configured in PostgreSQL system_settings or ENV.
"""
import os, sys, json, requests, urllib3, psycopg2

urllib3.disable_warnings(urllib3.exceptions.InsecureRequestWarning)

def get_credentials():
    db_url = os.getenv('DATABASE_URL')
    aap_host = os.getenv('AAP_HOST')
    aap_token = os.getenv('AAP_TOKEN')
    
    if db_url or os.path.exists('/var/run/postgresql'):
        try:
            conn = psycopg2.connect(
                host="127.0.0.1", port=5432, user="hermes",
                password=os.getenv("PGPASSWORD", "secret456"), dbname="hitl",
                connect_timeout=3
            )
            cur = conn.cursor()
            cur.execute("SELECT key, value FROM system_settings WHERE key IN ('aap_host', 'aap_token');")
            rows = dict(cur.fetchall())
            aap_host = rows.get('aap_host') or aap_host
            aap_token = rows.get('aap_token') or aap_token
            cur.close()
            conn.close()
        except Exception as e:
            pass
            
    return aap_host, aap_token

def main():
    host, token = get_credentials()
    print(f"AAP Host : {host}")
    print(f"AAP Token: {'***' + token[-4:] if token else 'None'}")
    
    if not host or not token:
        print("ERROR: AAP_HOST or AAP_TOKEN not found!")
        sys.exit(1)
        
    clean_host = host.replace("https://", "").replace("http://", "").strip().rstrip("/")
    proto = "http" if ("localhost" in clean_host or "127.0.0.1" in clean_host or "aap-server" in clean_host) else "https"
    
    headers = {"Authorization": f"Bearer {token}"}
    
    for base in [f"{proto}://{clean_host}/api/controller/v2", f"{proto}://{clean_host}/api/v2"]:
        print(f"\n--- Checking endpoint: {base} ---")
        
        # 1. Standard Job Templates
        try:
            r = requests.get(f"{base}/job_templates/?page_size=100", headers=headers, verify=False, timeout=5)
            if r.status_code == 200:
                results = r.json().get("results", [])
                print(f"✓ Found {len(results)} Standard Job Templates:")
                for item in results:
                    print(f"   [{item['id']}] {item['name']}")
            else:
                print(f"❌ /job_templates/ returned {r.status_code}: {r.text[:200]}")
        except Exception as e:
            print(f"❌ Failed to query /job_templates/: {e}")

        # 2. Workflow Job Templates
        try:
            r = requests.get(f"{base}/workflow_job_templates/?page_size=100", headers=headers, verify=False, timeout=5)
            if r.status_code == 200:
                results = r.json().get("results", [])
                print(f"✓ Found {len(results)} Workflow Job Templates:")
                for item in results:
                    print(f"   [WF-{item['id']}] {item['name']}")
            else:
                print(f"❌ /workflow_job_templates/ returned {r.status_code}")
        except Exception as e:
            print(f"❌ Failed to query /workflow_job_templates/: {e}")

if __name__ == "__main__":
    main()
