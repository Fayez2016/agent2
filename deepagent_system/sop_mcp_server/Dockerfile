FROM docker.io/python:3.11-slim

ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    DEBIAN_FRONTEND=noninteractive

WORKDIR /app

RUN apt-get update && apt-get upgrade -y --no-install-recommends \
    && rm -rf /var/lib/apt/lists/*

RUN pip install --no-cache-dir "mcp>=1.24.0,<2.0.0" "requests==2.34.2" "urllib3>=2.8.0"

COPY server.py /app/server.py

EXPOSE 8001

CMD ["python", "server.py"]
