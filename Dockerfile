# syntax=docker/dockerfile:1
FROM ubuntu:16.04 AS build
ARG TREZARCOIN_COMMIT=b9406c47cc0797b7bc5e4465660b822e47315bd0
ARG TREZARCOIN_ARCHIVE_SHA256=62b93a71bacf182a2535737e8dc7120327d3c10fc475584071ffb559659272e5
RUN apt-get update && apt-get install -y --no-install-recommends \
      autoconf automake build-essential ca-certificates curl libtool pkg-config \
      libboost-chrono-dev libboost-filesystem-dev libboost-program-options-dev \
      libboost-system-dev libboost-thread-dev libevent-dev libssl-dev \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /src
RUN curl --fail --show-error --location --retry 3 \
      "https://codeload.github.com/arqop/TrezarCoin/tar.gz/${TREZARCOIN_COMMIT}" \
      -o trezarcoin-source.tar.gz \
    && echo "${TREZARCOIN_ARCHIVE_SHA256}  trezarcoin-source.tar.gz" | sha256sum --check --strict \
    && tar -xzf trezarcoin-source.tar.gz --strip-components=1 \
    && rm trezarcoin-source.tar.gz

# The upstream release uses Berkeley DB 4.8 for wallet compatibility.
RUN curl --fail --show-error --location --retry 3 \
      https://download.oracle.com/berkeley-db/db-4.8.30.NC.tar.gz -o /tmp/bdb.tar.gz \
    && echo '12edc0df75bf9abd7f82f821795bcee50f42cb2e5f76a6a281b85732798364ef  /tmp/bdb.tar.gz' | sha256sum --check --strict \
    && mkdir /tmp/bdb \
    && tar -xzf /tmp/bdb.tar.gz -C /tmp/bdb --strip-components=1 \
    && cd /tmp/bdb \
    && sed -i 's/__atomic_compare_exchange/__atomic_compare_exchange_db/g' dbinc/atomic.h \
    && sed -i 's/atomic_init/atomic_init_db/g' dbinc/atomic.h mp/mp_region.c mp/mp_mvcc.c mp/mp_fget.c mutex/mut_method.c mutex/mut_tas.c \
    && cd build_unix \
    && ../dist/configure --prefix=/opt/bdb --enable-cxx --disable-shared --disable-replication --with-pic \
    && make -j4 libdb_cxx-4.8.a libdb-4.8.a \
    && make install_lib install_include \
    && rm -rf /tmp/bdb /tmp/bdb.tar.gz

RUN sh autogen.sh \
    && ./configure --enable-wallet --without-gui --without-miniupnpc \
      --disable-zmq --disable-tests --disable-bench \
      CPPFLAGS=-I/opt/bdb/include LDFLAGS=-L/opt/bdb/lib \
      CXXFLAGS='-O2 -std=c++11' \
    && make -j5 -C src trezarcoind trezarcoin-cli \
    && mkdir -p /out/bin /out/lib \
    && install -m 0755 src/trezarcoind src/trezarcoin-cli /out/bin/ \
    && ldd /out/bin/trezarcoind /out/bin/trezarcoin-cli > /tmp/linked-libraries \
    && awk '$1 ~ /^lib(boost_|ssl[.]|crypto[.]|event)/ {print $3}' /tmp/linked-libraries \
      | sort -u | xargs -r cp -L -t /out/lib

FROM debian:bookworm-slim
ARG TREZARCOIN_VERSION=2.1.3.0
ARG TREZARCOIN_COMMIT=b9406c47cc0797b7bc5e4465660b822e47315bd0
LABEL org.opencontainers.image.title="Trezarcoin" \
      org.opencontainers.image.description="Trezarcoin daemon built from pinned upstream source" \
      org.opencontainers.image.source="https://github.com/arqop/docker-trezarcoin" \
      org.opencontainers.image.documentation="https://github.com/arqop/docker-trezarcoin" \
      org.opencontainers.image.revision="${TREZARCOIN_COMMIT}" \
      org.opencontainers.image.version="${TREZARCOIN_VERSION}"
RUN apt-get update && apt-get install -y --no-install-recommends libstdc++6 openssl \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd --system --gid 10001 trezarcoin \
    && useradd --system --uid 10001 --gid 10001 --create-home --home-dir /home/trezarcoin --shell /usr/sbin/nologin trezarcoin \
    && install -d -o 10001 -g 10001 /home/trezarcoin/.trezarcoin /usr/share/doc/trezarcoin
COPY --from=build /out/bin/ /usr/local/bin/
COPY --from=build /out/lib/ /usr/local/lib/trezarcoin/
COPY licenses/upstream-COPYING /usr/share/doc/trezarcoin/upstream-COPYING
RUN echo /usr/local/lib/trezarcoin > /etc/ld.so.conf.d/trezarcoin.conf \
    && ldconfig \
    && ldd /usr/local/bin/trezarcoind /usr/local/bin/trezarcoin-cli > /tmp/linked-libraries \
    && ! grep -F 'not found' /tmp/linked-libraries \
    && rm /tmp/linked-libraries \
    && (HOME=/home/trezarcoin trezarcoind -? >/tmp/daemon-help 2>&1 || test $? -eq 1) \
    && grep -qi 'TrezarCoin Core Daemon version' /tmp/daemon-help \
    && rm /tmp/daemon-help
ENV HOME=/home/trezarcoin
WORKDIR /home/trezarcoin
USER 10001:10001
VOLUME ["/home/trezarcoin/.trezarcoin"]
EXPOSE 17298
HEALTHCHECK --interval=30s --timeout=10s --start-period=3m --retries=6 CMD trezarcoin-cli -datadir=/home/trezarcoin/.trezarcoin -conf=/home/trezarcoin/.trezarcoin/trezarcoin.conf -rpcconnect=127.0.0.1 -rpcport=17299 getblockcount >/dev/null || exit 1
ENTRYPOINT ["trezarcoind"]
CMD ["-datadir=/home/trezarcoin/.trezarcoin", "-conf=/home/trezarcoin/.trezarcoin/trezarcoin.conf", "-daemon=0", "-printtoconsole", "-testnet=0", "-listen=1", "-bind=0.0.0.0", "-port=17298", "-rpcport=17299", "-rpcallowip=127.0.0.1", "-gen=0", "-stakegen=0"]
