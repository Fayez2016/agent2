#!/usr/bin/env python3
"""Unified Stage-Gate Verification Runner for DeepAgent Release."""

import argparse
import json
import os
import re
import ssl
import subprocess
import sys
import urllib.request
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
SYSTEM_DIR = REPO_ROOT / "deepagent_system"


def check_preflight() -> list[str]:
    errors = []
    req_file = SYSTEM_DIR / "requirements.txt"
    text = req_file.read_text()
    if "ollama" in text.lower():
        errors.append("requirements.txt still references ollama")
    if "langchain-community" in text.lower():
        errors.append("requirements.txt still references unused langchain-community")
    for pkg in ("urllib3", "aiohttp", "deepagents", "langgraph"):
        if pkg not in text:
            errors.append(f"requirements.txt missing {pkg}")
    return errors


def check_code() -> list[str]:
    errors = []
    # 1. Ensure stale nested app/app is gone
    if (SYSTEM_DIR / "app" / "app").exists():
        errors.append("Stale nested deepagent_system/app/app still exists")

    # 2. Ensure no active ollama references in core app/ or web_ui/
    for target_dir in (SYSTEM_DIR / "app", SYSTEM_DIR / "web_ui"):
        for p in target_dir.rglob("*"):
            if p.is_file() and p.suffix in (".py", ".html", ".js"):
                content = p.read_text(errors="ignore")
                if re.search(r"\bollama\b", content, re.IGNORECASE):
                    errors.append(f"Found leftover ollama reference in {p}")

    # 3. Verify Python syntax across app/ and ansible_mcp_server.py
    py_files = list((SYSTEM_DIR / "app").rglob("*.py")) + [SYSTEM_DIR / "ansible_mcp_server.py"]
    for pf in py_files:
        res = subprocess.run([sys.executable, "-m", "py_compile", str(pf)], capture_output=True, text=True)
        if res.returncode != 0:
            errors.append(f"Syntax error in {pf}: {res.stderr.strip()}")

    # 4. Verify SKILL.md naming
    skills_dir = SYSTEM_DIR / "skills"
    for d in skills_dir.iterdir():
        if d.is_dir() and not (d / "SKILL.md").exists():
            errors.append(f"Skill directory {d.name} missing uppercase SKILL.md")

    # 5. Verify ansible_evaluate_job_run uses failed_groups
    mcp_src = (SYSTEM_DIR / "ansible_mcp_server.py").read_text()
    if '"failed_groups"' not in mcp_src:
        errors.append("ansible_mcp_server.py missing failed_groups in ansible_evaluate_job_run")

    return errors


def check_containers() -> list[str]:
    errors = []
    required_files = [
        SYSTEM_DIR / "deepagent.Dockerfile",
        SYSTEM_DIR / "ansible_mcp.Dockerfile",
        SYSTEM_DIR / "sop_mcp_server" / "Dockerfile",
        REPO_ROOT / "db" / "Dockerfile",
        SYSTEM_DIR / "mock_aap" / "mock_aap.Dockerfile",
        SYSTEM_DIR / "web_ui.Dockerfile",
        SYSTEM_DIR / "reverse_proxy" / "Containerfile",
        SYSTEM_DIR / "reverse_proxy" / "nginx.conf",
    ]
    for f in required_files:
        if not f.exists():
            errors.append(f"Missing container build file: {f}")

    nginx_conf = (SYSTEM_DIR / "reverse_proxy" / "nginx.conf").read_text()
    for directive in ("server_tokens off;", "X-Frame-Options", "Content-Security-Policy", "listen 9443 ssl;"):
        if directive not in nginx_conf:
            errors.append(f"nginx.conf missing required directive: {directive}")
    if "listen 8080" in nginx_conf:
        errors.append("nginx.conf still listens on unencrypted port 8080")
    return errors


def check_network(host: str = "127.0.0.1") -> list[str]:
    errors = []
    # Verify 8080, 8443, and 8642 are NOT exposed externally
    for closed_port in (8080, 8443, 8642):
        try:
            urllib.request.urlopen(f"http://{host}:{closed_port}/health", timeout=2)
            errors.append(f"Port {closed_port} is unexpectedly reachable on {host}")
        except Exception:
            pass

    # Verify 9443 responds with security headers
    ctx = ssl.create_default_context()
    ctx.check_hostname = False
    ctx.verify_mode = ssl.CERT_NONE
    try:
        with urllib.request.urlopen(f"https://{host}:9443/health", timeout=5, context=ctx) as resp:
            hdrs = {k.lower(): v for k, v in resp.headers.items()}
            if "x-frame-options" not in hdrs:
                errors.append("HTTPS :9443 missing X-Frame-Options header")
            if "content-security-policy" not in hdrs:
                errors.append("HTTPS :9443 missing Content-Security-Policy header")
    except Exception as exc:
        errors.append(f"HTTPS :9443 health check failed: {exc}")
    return errors


def check_airgap_e2e() -> list[str]:
    errors = []
    e2e_script = SYSTEM_DIR / "tests" / "run_all_verification_tests.py"
    if e2e_script.exists():
        res = subprocess.run([sys.executable, str(e2e_script)], capture_output=True, text=True)
        if res.returncode != 0:
            errors.append(f"E2E verification suite failed (rc={res.returncode})")
    return errors


STAGES = {
    "preflight": check_preflight,
    "code": check_code,
    "containers": check_containers,
    "network": check_network,
    "airgap-e2e": check_airgap_e2e,
}


def main() -> int:
    parser = argparse.ArgumentParser(description="DeepAgent Release Stage-Gate Runner")
    parser.add_argument("--stage", choices=list(STAGES.keys()) + ["all"], required=True)
    args = parser.parse_args()

    run_list = list(STAGES.keys()) if args.stage == "all" else [args.stage]
    report = {}
    failed = False

    for st in run_list:
        errs = STAGES[st]()
        report[st] = {"status": "PASS" if not errs else "FAIL", "errors": errs}
        if errs:
            failed = True

    print(json.dumps(report, indent=2))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
