FROM creativeprojects/resticprofile:0.34.0

RUN apk add --no-cache \
    sqlite \
    tzdata

RUN printf '#!/bin/sh\nenv_file="${BACKUP_ENV_FILE:-/run/secrets/.env}"\nif [ -r "$env_file" ]; then\n  set -a\n  . "$env_file"\n  set +a\nfi\nexec /usr/bin/resticprofile "$@"\n' > /usr/local/bin/resticprofile \
    && chmod +x /usr/local/bin/resticprofile

ENTRYPOINT ["/bin/sh", "-c", "resticprofile --config /resticprofile/profiles.yaml schedule --all && exec crond -f -l 2"]