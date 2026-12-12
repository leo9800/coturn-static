FROM alpine AS builder
ARG OPENSSL_GIT_TAG=openssl-4.1.1
ARG LIBEVENT_GIT_TAG=release-2.1.13-stable
ARG COTURN_GIT_TAG=4.19.2
ENV DESTDIR=/dst
RUN mkdir /src /dst
RUN apk update --no-cache --no-progress && \
    apk upgrade --no-cache --no-progress && \
    apk add --no-cache --no-progress git abuild build-base pkgconf cmake ninja perl linux-headers
WORKDIR /src
RUN git clone --progress --depth 1 --branch ${OPENSSL_GIT_TAG} https://github.com/openssl/openssl.git
RUN git clone --progress --depth 1 --branch ${LIBEVENT_GIT_TAG} https://github.com/libevent/libevent.git
RUN git clone --progress --depth 1 --branch ${COTURN_GIT_TAG} https://github.com/coturn/coturn
WORKDIR /src/openssl
RUN . /usr/share/abuild/default.conf && ./Configure \
    --prefix=/usr \
    --libdir=lib \
    --openssldir=/etc/ssl \
    enable-ktls \
    no-fips \
    no-zlib \
    no-async \
    no-comp \
    no-idea \
    no-mdc2 \
    no-rc5 \
    no-ec2m \
    no-ssl3 \
    no-seed \
    no-weak-ssl-ciphers \
    no-shared \
    $CPPFLAGS \
    $CFLAGS \
    $LDFLAGS \
    -Wa,--noexecstack && \
    make -j$(nproc) && \
    make install DESTDIR=${DESTDIR}
WORKDIR /src/libevent
RUN . /usr/share/abuild/default.conf && mkdir build && cd build && \
    CPPFLAGS="${CPPFLAGS} -I ${DESTDIR}/usr/include" \
    LDFLAGS="${LDFLAGS} \
        ${DESTDIR}/usr/lib/libssl.a \
        ${DESTDIR}/usr/lib/libcrypto.a" \
    cmake .. \
    -DOPENSSL_ROOT_DIR=${DESTDIR}/usr/include \
    -DOPENSSL_CRYPTO_LIBRARY=${DESTDIR}/usr/lib/libcrypto.a \
    -DOPENSSL_SSL_LIBRARY=${DESTDIR}/usr/lib/libssl.a \
    -DCMAKE_INSTALL_PREFIX=/usr \
    -DCMAKE_POLICY_VERSION_MINIMUM=3.5 && \
    cmake --build . && \
    DESTDIR=${DESTDIR} cmake --install .
WORKDIR /src/coturn
RUN . /usr/share/abuild/default.conf && \
    PKG_CONFIG_PATH=${DESTDIR}/usr/lib/pkgconfig/:/usr/lib/pkgconfig/ \
    CPPFLAGS="${CPPFLAGS} -I${DESTDIR}/usr/include" \
    LDFLAGS="${LDFLAGS} -s -static \
        -L${DESTDIR}/usr/lib \
        ${DESTDIR}/usr/lib/libssl.a \
        ${DESTDIR}/usr/lib/libcrypto.a \
        ${DESTDIR}/usr/lib/libevent.a \
        ${DESTDIR}/usr/lib/libevent_core.a \
        ${DESTDIR}/usr/lib/libevent_extra.a \
        ${DESTDIR}/usr/lib/libevent_openssl.a \
        ${DESTDIR}/usr/lib/libevent_pthreads.a" \
    TURN_NO_PQ=1 \
    TURN_NO_HIREDIS=1 \
    TURN_NO_SQLITE=1 \
    TURN_NO_MYSQL=1 \
    TURN_NO_PROMETHEUS=1 \
    TURN_NO_MONGO=1 \
    TURN_NO_SYSTEMD=1 \
    ./configure --prefix=/usr --disable-rpath && \
    make -j$(nproc) && \
    make install

FROM alpine AS prod
RUN apk update --no-cache --no-progress && \
    apk upgrade --no-cache --no-progress && \
    apk add --no-cache --no-progress ca-certificates && \
    update-ca-certificates
RUN --mount=type=bind,from=builder,source=/dst,target=/dst \
    cp -rp /dst/usr/bin/turn* /usr/local/bin/
