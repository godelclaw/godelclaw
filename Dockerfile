FROM ubuntu:24.04

# The packages of the native quickstart; Python 3 runs only the build tools.
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential git pkg-config python3 ca-certificates \
    libgmp-dev libcurl4-openssl-dev libpcre2-dev libsqlite3-dev libyaml-dev \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /opt/godelclaw
# Owned by the account that runs it, so the checkout's umask does not matter.
COPY --chown=10001:10001 . .
RUN ./scripts/build_cetta.sh --profile native --prolog 0 --prefix /opt/cetta \
    && rm -rf .build \
    && useradd --create-home --uid 10001 agent \
    && mkdir -p /state && chown agent:agent /state

ENV PATH="/opt/cetta:${PATH}" \
    CETTA_BIN="/opt/cetta/cetta" \
    XDG_STATE_HOME="/state"
USER agent
VOLUME ["/state"]
ENTRYPOINT ["./run.sh", "--mode"]
CMD ["iter"]
