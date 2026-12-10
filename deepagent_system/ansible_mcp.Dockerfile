FROM docker.io/python:3.11-slim

ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    DEBIAN_FRONTEND=noninteractive

WORKDIR /app

RUN apt-get update && apt-get upgrade -y --no-install-recommends \
    && rm -rf /var/lib/apt/lists/*

RUN pip install --no-cache-dir \
    "mcp>=1.24.0,<2.0.0" \
    "requests==2.34.2" \
    "urllib3>=2.8.0" \
    "aiohttp>=3.14.5" \
    "flask==3.1.3" \
    psycopg2-binary

COPY ansible_mcp_server.py /app/ansible_mcp_server.py

EXPOSE 8000 5000

CMD ["python", "ansible_mcp_server.py"]
