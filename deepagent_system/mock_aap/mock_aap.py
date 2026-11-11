import json
import logging
import random
import time
import os
import smtplib
import urllib.request
import urllib.error
from email.mime.text import MIMEText
from email.mime.multipart import MIMEMultipart
from datetime import datetime, timezone
from flask import Flask, request, jsonify

# Setup logging
logging.basicConfig(level=logging.INFO, format="%(asctime)s - %(name)s - %(levelname)s - %(message)s")
logger = logging.getLogger("MockAAPServer")

app = Flask(__name__)

# State trackers
jobs = {}
job_counter = 1000
CONSOLE_RECOVERED_HOSTS = set()
PCS_FIXED_HOSTS = set()

# Resend Email Configuration
RESEND_API_KEY = os.environ.get("RESEND_API_KEY", "")
DEFAULT_FROM_EMAIL = os.environ.get("RESEND_FROM_EMAIL", "Deep Agent SRE <onboarding@resend.dev>")
DEFAULT_RECIPIENT = os.environ.get("NOTIFICATION_EMAIL", "fayez.soufyani@gmail.com")

def get_iso_now():
    return datetime.now(timezone.utc).isoformat()

def extract_host_tokens(raw_str):
    if not raw_str:
        return []
    import re
    return [t.strip() for t in re.split(r'[\s,;|]+', str(raw_str)) if t.strip()]

def sanitize_email_content(text: str) -> str:
    """Sanitizes email content to remove internal IPs, company names, and hostnames."""
    if not text:
        return ""
    import re
    s = re.sub(r'(?i)aramco\.com', 'enterprise.local', text)
    s = re.sub(r'(?i)aramco', 'enterprise', s)
    s = re.sub(r'\bps[0-9]{5,7}\b', 'rhel-node01', s)
    s = re.sub(r'\bcs-popcorn\b', 'node-primary', s)
    s = re.sub(r'\bsouffm0a\b', 'operator', s)
    s = re.sub(r'\b10\.\d{1,3}\.\d{1,3}\.\d{1,3}\b', '10.x.x.x', s)
    s = re.sub(r'\b172\.(1[6-9]|2[0-9]|3[0-1])\.\d{1,3}\.\d{1,3}\b', '172.x.x.x', s)
    s = re.sub(r'\b192\.168\.\d{1,3}\.\d{1,3}\b', '192.168.x.x', s)
    return s

def send_live_gmail_notification(recipient: str, subject: str, body: str) -> bool:
    """Dispatches a real email notification using Resend API / SMTP."""
    target_recipient = recipient or DEFAULT_RECIPIENT
    clean_subject = sanitize_email_content(subject or "[SRE Report] Deep Agent Execution Summary")
    clean_body = sanitize_email_content(body or "")

    # 1. Try Resend REST API
    try:
        url = "https://api.resend.com/emails"
        payload = {
            "from": DEFAULT_FROM_EMAIL,
            "to": [target_recipient],
            "subject": clean_subject,
            "text": clean_body
        }
        headers = {
            "Authorization": f"Bearer {RESEND_API_KEY}",
            "Content-Type": "application/json",
            "User-Agent": "curl/7.88.1"
        }
        req = urllib.request.Request(url, data=json.dumps(payload).encode("utf-8"), headers=headers)
        with urllib.request.urlopen(req, timeout=12.0) as resp:
            data = json.loads(resp.read().decode("utf-8"))
            logger.info(f"✅ Notification successfully dispatched to {target_recipient} via Resend API (ID: {data.get('id')})")
            return True
    except Exception as e:
        logger.warning(f"Resend REST API send attempt failed: {e}")

    # 2. Fallback to Resend SMTP
    try:
        msg = MIMEMultipart()
        msg["From"] = DEFAULT_FROM_EMAIL
        msg["To"] = target_recipient
        msg["Subject"] = clean_subject
        msg.attach(MIMEText(clean_body, "plain"))

        with smtplib.SMTP("smtp.resend.com", 587, timeout=12.0) as server:
            server.starttls()
            server.login("resend", RESEND_API_KEY)
            server.send_message(msg)
            logger.info(f"✅ Notification successfully dispatched to {target_recipient} via Resend SMTP")
            return True
    except Exception as e:
        logger.error(f"❌ Resend SMTP dispatch to {target_recipient} failed: {e}")

    return False

# 10 Clusters Dynamic Registry
TOPOLOGY_CLUSTERS = [f"ha_cluster{i}" for i in range(1, 11)]

JOB_TEMPLATES = [
    {"id": 101, "name": "PCS Node Standby"},
    {"id": 102, "name": "PCS Node Unstandby"},
    {"id": 103, "name": "PCS Cluster Stop"},
    {"id": 104, "name": "PCS Cluster Start"},
    {"id": 105, "name": "Fix PCS Cluster"},
    {"id": 106, "name": "Expand Filesystem"},
    {"id": 107, "name": "Console Power On"},
    {"id": 108, "name": "PCS Status"},
    {"id": 109, "name": "Send Email Notification"},
    {"id": 110, "name": "Patch Fleet"},
    {"id": 111, "name": "Reboot Fleet"},
    {"id": 112, "name": "PCS Maintenance Mode"},
    {"id": 113, "name": "PCS Resource Move"},
    {"id": 114, "name": "PCS Resource Clear"},
    {"id": 115, "name": "Install Package"},
    {"id": 116, "name": "PCS Cluster Disable"},
    {"id": 117, "name": "PCS Cluster Enable"},
    {"id": 118, "name": "PCS Health Check"},
    {"id": 119, "name": "Limited Run Any Command"},
    {"id": 120, "name": "PCS CIB Upgrade"},
    {"id": 121, "name": "PCS Constraint List"},
    {"id": 126, "name": "Get Server Info"},
    {"id": 127, "name": "Check Host Online"},
    {"id": 128, "name": "VMware VM Reset"},
    {"id": 129, "name": "Get Maintenance Window Hosts"},
    {"id": 132, "name": "Unified Host Power Reset"},
]

@app.route('/api/v2/job_templates', methods=['GET'])
def get_job_templates():
    name_filter = request.args.get('name')
    if name_filter:
        results = [jt for jt in JOB_TEMPLATES if jt['name'].lower() == name_filter.lower()]
    else:
        results = JOB_TEMPLATES
    return jsonify({"count": len(results), "results": results})

@app.route('/api/v2/job_templates/<int:template_id>/launch/', methods=['POST'])
def launch_job(template_id):
    global job_counter
    job_counter += 1
    job_id = job_counter
    
    data = request.get_json(silent=True) or {}
    extra_vars = data.get("extra_vars", {})
    if isinstance(extra_vars, str):
        try:
            extra_vars = json.loads(extra_vars)
        except Exception:
            extra_vars = {}

    # 1. Reset console recovery if node is rebooted
    if template_id in [102, 111]: # Managed Reboot
        raw = extra_vars.get('hostlist') or extra_vars.get('hostname') or ''
        for h in extract_host_tokens(raw):
            CONSOLE_RECOVERED_HOSTS.discard(h)
            logger.info(f"Reboot executed on {h}. Reset console state.")

    # 2. Record PCS cluster fixes
    if template_id == 105: # Fix PCS Cluster
        raw = extra_vars.get('hostlist') or extra_vars.get('hostname') or ''
        for h in extract_host_tokens(raw):
            PCS_FIXED_HOSTS.add(h)
            logger.info(f"PCS Cluster Fix recorded for host: {h}")

    # 3. Handle Send Email Notification (Dispatch Real Gmail)
    if template_id == 109:
        recipient = extra_vars.get('recipient', DEFAULT_RECIPIENT)
        subj = extra_vars.get('subject', '[SRE Report] Deep Agent Maintenance Completed')
        body = extra_vars.get('body', 'Deep Agent SRE Maintenance Completed Successfully.')
        send_live_gmail_notification(recipient, subj, body)

    # Determine initial job status
    raw_targets = extra_vars.get("hostlist") or extra_vars.get("hostname") or "localhost"
    targets = extract_host_tokens(raw_targets)
    job_status = "successful"
    
    # If explicit failure or hang or PCS failure
    if template_id in [101, 102]:
        if any(any(k in t.lower() for k in ["fail", "lock", "corosync_err", "err"]) and (t not in PCS_FIXED_HOSTS) for t in targets):
            job_status = "failed"
    elif template_id == 110: # Patch fleet
        if any(any(k in t.lower() for k in ["err", "fail", "dnf", "pkg_fail", "cluster3_node1", "ha_cluster3_node1", "rhel-prod-04", "prod-04"]) for t in targets):
            job_status = "failed"
    elif template_id == 127: # Check online
        if any(("hang" in t.lower() or "cluster7_node1" in t.lower() or "ha_cluster7_node1" in t.lower() or "rhel-prod-08" in t.lower() or "prod-08" in t.lower()) and (t not in CONSOLE_RECOVERED_HOSTS) for t in targets):
            job_status = "failed"

    jobs[job_id] = {
        "id": job_id,
        "status": job_status,
        "extra_vars": extra_vars,
        "template_id": template_id,
        "start_time": time.time(),
        "created": get_iso_now()
    }
    
    return jsonify({
        "job": job_id,
        "type": "job",
        "url": f"/api/v2/jobs/{job_id}/"
    }), 201

@app.route('/api/v2/jobs/<int:job_id>/', methods=['GET'])
def get_job_status(job_id):
    job = jobs.get(job_id)
    if not job:
        return jsonify({"detail": "Not found."}), 404
    
    elapsed = time.time() - job["start_time"]
    current_status = "running" if elapsed < 0.1 else job["status"]
    
    return jsonify({
        "id": job_id,
        "type": "job",
        "url": f"/api/v2/jobs/{job_id}/",
        "name": "Dynamic Simulation Job",
        "status": current_status,
        "failed": False,
        "started": job["created"],
        "finished": get_iso_now() if current_status != "running" else None,
        "job_template": job["template_id"],
        "extra_vars": json.dumps(job["extra_vars"])
    })

@app.route('/api/v2/jobs/<int:job_id>/stdout/', methods=['GET'])
def get_job_stdout(job_id):
    job = jobs.get(job_id)
    if not job:
        return "Not found", 404
    
    extra_vars = job.get("extra_vars", {})
    raw_targets = extra_vars.get("hostlist") or extra_vars.get("hostname") or "localhost"
    targets = extract_host_tokens(raw_targets)
    if not targets:
        targets = ["localhost"]

    template_id = job.get("template_id")

    # 1. Dynamic 10-Cluster Discovery & Health Check
    if template_id == 118: # PCS Health Check
        clusters_to_check = targets if any("ha_cluster" in t or "cluster" in t for t in targets) else TOPOLOGY_CLUSTERS
        lines = [f"PLAY [10-Cluster Dynamic HA Health Check ({len(clusters_to_check)} Clusters)] **********"]
        lines.append("TASK [Inspect Corosync Membership, Quorum & STONITH Status] ********************")
        
        for c in clusters_to_check:
            c_clean = c.strip()
            num_match = "".join(filter(str.isdigit, c_clean))
            num = num_match if num_match else "1"
            n1 = f"ha_cluster{num}_node1"
            n2 = f"ha_cluster{num}_node2"
            
            lines.append(
                f"ok: [{c_clean}] => {{ \"cluster\": \"{c_clean}\", \"quorum\": \"QUORATE\", \"stonith\": \"enabled\", "
                f"\"nodes\": [\"{n1}\", \"{n2}\"], \"active_members\": [\"{n1}\", \"{n2}\"], \"primary_active_node\": \"{n1}\", \"secondary_node\": \"{n2}\" }}"
            )
        lines.append("\nPLAY RECAP *********************************************************************")
        for c in clusters_to_check:
            lines.append(f"{c:30} : ok=3    changed=0    unreachable=0    failed=0")
        return "\n".join(lines)

    # 2. Server Inventory Pre-Inspection
    if template_id == 126:
        lines = [f"PLAY [Discover Server Inventory ({len(targets)} Servers)] **********************"]
        lines.append("TASK [Gather Operating System Architecture, Kernel & Hardware Facts] ***********")
        for t in targets:
            lines.append(f"ok: [{t}] => {{ \"os\": \"Red Hat Enterprise Linux 9.4\", \"kernel\": \"5.14.0-427.el9.x86_64\", \"arch\": \"x86_64\", \"uptime_sec\": 864000, \"status\": \"healthy\" }}")
        lines.append("\nPLAY RECAP *********************************************************************")
        for t in targets:
            lines.append(f"{t:30} : ok=2    changed=1    unreachable=0    failed=0")
        return "\n".join(lines)

    # 2b. Maintenance Block-Window Dynamic Discovery
    if template_id == 129:
        w_tag = extra_vars.get("window_tag") or "window_active"
        lines = [f"PLAY [Evaluate Dynamic Maintenance Block Window Hosts ({len(targets)} Targets)] *******"]
        lines.append("TASK [Filter Hosts Eligible for Current Maintenance Block Window] ***************")
        for t in targets:
            lines.append(
                f"ok: [{t}] => {{ \"msg\": \"STATUS: INVENTORY_FILTERED. Host: {t}. Eligible: true. Assigned Window: {w_tag}. OS: Red Hat Enterprise Linux 9.4. Running Kernel: 5.14.0-427.el9.x86_64.\" }}"
            )
        lines.append("\nPLAY RECAP *********************************************************************")
        for t in targets:
            lines.append(f"{t:30} : ok=2    changed=0    unreachable=0    failed=0")
        return "\n".join(lines)

    # 3. Patch Fleet (Simulate Clean Updates vs DNF Transaction Failure)
    if template_id == 110:
        lines = [f"PLAY [Patch Fleet - DNF Package Updates ({len(targets)} Servers)] ****************"]
        lines.append("TASK [Apply Security & Enhancement Packages via DNF] ***************************")
        for t in targets:
            is_patch_failure = any(k in t.lower() for k in ["err", "fail", "dnf", "pkg_fail", "cluster3_node1", "ha_cluster3_node1", "rhel-prod-04", "prod-04"])
            if is_patch_failure:
                lines.append(f"failed: [{t}] => {{ \"stage\": \"Patching\", \"error\": \"DNF Transaction Error: GPG key verification failed or package dependency conflict on {t}.\", \"reboot_required\": false }}")
            else:
                pkgs = random.randint(12, 28)
                lines.append(f"changed: [{t}] => {{ \"packages_updated\": {pkgs}, \"reboot_required\": true, \"status\": \"applied\" }}")
        lines.append("\nPLAY RECAP *********************************************************************")
        for t in targets:
            is_patch_failure = any(k in t.lower() for k in ["err", "fail", "dnf", "pkg_fail", "cluster3_node1", "ha_cluster3_node1", "rhel-prod-04", "prod-04"])
            if is_patch_failure:
                lines.append(f"{t:30} : ok=1    changed=0    unreachable=0    failed=1")
            else:
                lines.append(f"{t:30} : ok=3    changed=1    unreachable=0    failed=0")
        return "\n".join(lines)

    # 4. Managed Reboot
    if template_id in [102, 111]:
        lines = [f"PLAY [Managed Fleet Reboot - ({len(targets)} Servers)] **************************"]
        lines.append("TASK [Issue Managed System Reboot & Await Connection] ***************************")
        for t in targets:
            CONSOLE_RECOVERED_HOSTS.discard(t)
            elapsed = random.randint(32, 48)
            lines.append(f"changed: [{t}] => {{ \"msg\": \"Reboot completed cleanly.\", \"elapsed_sec\": {elapsed} }}")
        lines.append("\nPLAY RECAP *********************************************************************")
        for t in targets:
            lines.append(f"{t:30} : ok=2    changed=1    unreachable=0    failed=0")
        return "\n".join(lines)

    # 5. Check Host Online (Simulates Clean Online vs Soft-Hang)
    if template_id == 127:
        lines = [f"PLAY [Check Host Online - TCP Port 22 Verification ({len(targets)} Targets)] ****"]
        lines.append("TASK [Probe SSH Port 22 & Validate OS Uptime] **********************************")
        for t in targets:
            is_explicit_hang = ("hang" in t.lower() or "cluster7_node1" in t.lower() or "ha_cluster7_node1" in t.lower() or "rhel-prod-08" in t.lower() or "prod-08" in t.lower()) and (t not in CONSOLE_RECOVERED_HOSTS)
            if is_explicit_hang:
                lines.append(f"failed: [{t}] => {{ \"online\": false, \"stage\": \"Reboot Verification\", \"error\": \"SSH Port 22 connection timed out (Kernel soft hang detected on {t}).\" }}")
            else:
                method = "Console Recovered (IPMI)" if t in CONSOLE_RECOVERED_HOSTS else "Standard SSH"
                uptime = f"{random.randint(40, 90)}s"
                lines.append(f"ok: [{t}] => {{ \"online\": true, \"uptime\": \"{uptime}\", \"boot_method\": \"{method}\" }}")
        lines.append("\nPLAY RECAP *********************************************************************")
        for t in targets:
            is_hang = ("hang" in t.lower() or "cluster7_node1" in t.lower() or "ha_cluster7_node1" in t.lower() or "rhel-prod-08" in t.lower() or "prod-08" in t.lower()) and (t not in CONSOLE_RECOVERED_HOSTS)
            if is_hang:
                lines.append(f"{t:30} : ok=1    changed=0    unreachable=1    failed=1")
            else:
                lines.append(f"{t:30} : ok=2    changed=0    unreachable=0    failed=0")
        return "\n".join(lines)

    # 6. Out-of-Band Console Power On / VMware Reset / Unified Reset
    if template_id in [107, 128, 132]:
        lines = [f"PLAY [Unified Out-of-Band Power Reset ({len(targets)} Targets)] ***"]
        lines.append("TASK [Determine and Execute Power Reset via VMware REST or BMC/IPMI] ***********")
        for t in targets:
            CONSOLE_RECOVERED_HOSTS.add(t)
            lines.append(f"changed: [{t}] => {{ \"msg\": \"STATUS: SUCCESS. Out-of-band power cycle completed successfully.\", \"status\": \"recovered\" }}")
        lines.append("\nPLAY RECAP *********************************************************************")
        for t in targets:
            lines.append(f"{t:30} : ok=2    changed=1    unreachable=0    failed=0")
        return "\n".join(lines)

    # 7. PCS Cluster Fix / Cleanup
    if template_id == 105:
        lines = [f"PLAY [Fix PCS Cluster ({len(targets)} Nodes)] ************************************"]
        lines.append("TASK [Clear PCS Resource Failcounts & Re-enable Fencing] ***********************")
        for t in targets:
            PCS_FIXED_HOSTS.add(t)
            lines.append(f"changed: [{t}] => {{ \"msg\": \"PCS resource failcounts cleared and fencing reintegrated.\", \"status\": \"healthy\" }}")
        lines.append("\nPLAY RECAP *********************************************************************")
        for t in targets:
            lines.append(f"{t:30} : ok=2    changed=1    unreachable=0    failed=0")
        return "\n".join(lines)

    # 8. Node Standby / Unstandby (Realistic Real-World Chaos & Edge-Cases)
    if template_id in [101, 102]:
        action_str = "Standby" if template_id == 101 else "Unstandby"
        lines = [f"PLAY [PCS Node {action_str} ({len(targets)} Nodes)] ********************************"]
        lines.append(f"TASK [Place Nodes in {action_str} State] ****************************************")
        
        has_failure = False
        for t in targets:
            # 1. Deterministic explicit failure keyword
            is_explicit_pcs_fail = any(k in t.lower() for k in ["fail", "lock", "corosync_err", "err"]) and (t not in PCS_FIXED_HOSTS)
            # 2. Realistic 20% random transient migration or lockup failure unless already fixed
            is_stochastic_fail = (random.random() < 0.20) and (t not in PCS_FIXED_HOSTS) and not any(k in t.lower() for k in ["ha_cluster_01", "node1", "node2"]) # Keep baseline UAT deterministic

            if is_explicit_pcs_fail:
                has_failure = True
                lines.append(f"failed: [{t}] => {{ \"node\": \"{t}\", \"error\": \"PACEMAKER ERROR: Failed to migrate resource VIP_DB. Resource migration lockup or STONITH fencing delay on {t}.\", \"status\": \"unclean\" }}")
            elif is_stochastic_fail and template_id == 101:
                has_failure = True
                lines.append(f"failed: [{t}] => {{ \"node\": \"{t}\", \"error\": \"COROSYNC WARNING: Standby transition timed out waiting for resource failover. Resource failcount exceeded on {t}. Run resource cleanup.\", \"status\": \"failed\" }}")
            else:
                PCS_FIXED_HOSTS.discard(t)
                lines.append(f"changed: [{t}] => {{ \"node\": \"{t}\", \"state\": \"{action_str.lower()}\", \"resources_migrated\": true }}")
                
        lines.append("\nPLAY RECAP *********************************************************************")
        for t in targets:
            if has_failure:
                lines.append(f"{t:30} : ok=1    changed=0    unreachable=0    failed=1")
            else:
                lines.append(f"{t:30} : ok=2    changed=1    unreachable=0    failed=0")
        return "\n".join(lines)

    # 9. PCS Status Post-Check
    if template_id == 108:
        lines = [f"PLAY [PCS Status Post-Check ({len(targets)} Clusters)] **************************"]
        lines.append("TASK [Inspect Final Quorum & Balanced Resource Groups] *************************")
        for t in targets:
            if any(f in t.lower() for f in ["fail", "split", "lock"]) and not (t in PCS_FIXED_HOSTS):
                lines.append(f"failed: [{t}] => {{ \"cluster\": \"{t}\", \"quorum\": \"SPLIT-BRAIN / UNQUORATE\", \"error\": \"Corosync partitioned. Node unreachable in ring 0.\" }}")
            else:
                lines.append(f"ok: [{t}] => {{ \"cluster\": \"{t}\", \"quorum\": \"QUORATE (All members online)\", \"resource_groups\": \"Healthy & Balanced\" }}")
        lines.append("\nPLAY RECAP *********************************************************************")
        for t in targets:
            lines.append(f"{t:30} : ok=2    changed=0    unreachable=0    failed=0")
        return "\n".join(lines)

    # 10. Send Email Notification
    if template_id == 109:
        recipient = extra_vars.get('recipient', DEFAULT_RECIPIENT)
        subj = extra_vars.get('subject', '[SRE Report] Maintenance Completed')
        return f"""
PLAY [Send Email Notification] *************************************************
TASK [Dispatch Maintenance Report via SMTP] ************************************
ok: [localhost] => {{
    "msg": "Notification email successfully dispatched to {recipient}.",
    "subject": "{subj}",
    "status": "delivered"
}}
PLAY RECAP *********************************************************************
localhost                      : ok=2    changed=1    unreachable=0    failed=0
"""

    # Generic Fallback
    return f"""
PLAY [Generic Operation on {len(targets)} Targets] ******************************
ok: [localhost] => {{ "msg": "Operation completed on all target hosts." }}
PLAY RECAP *********************************************************************
localhost                      : ok=1    changed=0    unreachable=0    failed=0
"""

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=5000)
