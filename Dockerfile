FROM alpine AS builder
ARG OPENSSL_GIT_TAG=openssl-4.1.1
ARG LIBEVENT_GIT_TAG=release-2.1.13-stable
ARG COTURN_GIT_TAG=4.19.2
ENV PREFIX=/dst
RUN mkdir /src /dst
RUN apk update --no-cache --no-progress && \
    apk upgrade --no-cache --no-progress && \
    apk add --no-cache --no-progress git build-base pkgconf cmake perl linux-headers
WORKDIR /src
RUN git clone --progress --depth 1 --branch ${OPENSSL_GIT_TAG} https://github.com/openssl/openssl.git
RUN git clone --progress --depth 1 --branch ${LIBEVENT_GIT_TAG} https://github.com/libevent/libevent.git
RUN git clone --progress --depth 1 --branch ${COTURN_GIT_TAG} https://github.com/coturn/coturn
WORKDIR /src/openssl
RUN ./Configure --prefix=${PREFIX} no-shared
RUN make -j$(nproc)
RUN make install
WORKDIR /src/libevent
RUN mkdir build && cd build && cmake .. \
    -DCMAKE_PREFIX_PATH=${PREFIX} \
    -DCMAKE_INSTALL_PREFIX=${PREFIX} \
    -DCMAKE_POLICY_VERSION_MINIMUM=3.5 && \
    make -j$(nproc) && \
    make install
WORKDIR /src/coturn
RUN PKG_CONFIG_PATH=${PREFIX}/lib64/pkgconfig/:${PREFIX}/lib/pkgconfig/:/usr/lib/pkgconfig/ \
    LDFLAGS="-s -static \
        ${PREFIX}/lib64/libssl.a \
        ${PREFIX}/lib64/libcrypto.a \
        ${PREFIX}/lib/libevent.a \
        ${PREFIX}/lib/libevent_core.a \
        ${PREFIX}/lib/libevent_extra.a \
        ${PREFIX}/lib/libevent_openssl.a \
        ${PREFIX}/lib/libevent_pthreads.a" \
    TURN_NO_PQ=1 \
    TURN_NO_HIREDIS=1 \
    TURN_NO_SQLITE=1 \
    TURN_NO_MYSQL=1 \
    TURN_NO_PROMETHEUS=1 \
    TURN_NO_MONGO=1 \
    TURN_NO_SYSTEMD=1 \
    ./configure --prefix=${PREFIX} --disable-rpath
RUN make -j$(nproc)
RUN make install

FROM alpine AS PROD
RUN apk update --no-cache --no-progress && \
    apk upgrade --no-cache --no-progress && \
    apk add --no-cache --no-progress ca-certificates && \
    update-ca-certificates
RUN --mount=type=bind,from=builder,source=/dst,target=/dst \
	cp -rp /dst/bin/turn* /usr/local/bin/
