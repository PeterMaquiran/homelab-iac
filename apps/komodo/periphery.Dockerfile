ARG PERIPHERY_TAG
FROM ghcr.io/moghtech/komodo-periphery:${PERIPHERY_TAG:-2}

ARG KOMODO_ROOT
ENV KOMODO_ROOT=${KOMODO_ROOT}
ENV PERIPHERY_ROOT_DIRECTORY=${KOMODO_ROOT}

RUN apt-get update \
 && apt-get install -y --no-install-recommends make \
 && rm -rf /var/lib/apt/lists/*