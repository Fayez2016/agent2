FROM docker.io/python:3.11-slim

ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    DEBIAN_FRONTEND=noninteractive

WORKDIR /app

RUN apt-get update && apt-get upgrade -y --no-install-recommends \
    && rm -rf /var/lib/apt/lists/*

RUN pip install --no-cache-dir "flask==3.1.3" "requests==2.34.2" "urllib3>=2.8.0"

COPY mock_aap.py /app/mock_aap.py

EXPOSE 5000

CMD ["python", "mock_aap.py"]
