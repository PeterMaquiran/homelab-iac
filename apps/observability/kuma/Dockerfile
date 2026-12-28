FROM python:3.12-alpine
WORKDIR /seed

# Install pinned dependencies (replace == versions with your verified lock/hashes)
RUN pip install --no-cache-dir \
    PyYAML==6.0.2 \
    "python-socketio[client]==5.12.0" \
    websocket-client==1.8.0

COPY seed_uptime_kuma.py /seed/seed_uptime_kuma.py

# Run as unprivileged user
USER 65534:65534

ENTRYPOINT ["python", "/seed/seed_uptime_kuma.py"]