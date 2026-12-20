# Pin the upstream source: Alps does not publish an ARM64 release binary.
ARG ALPS_REVISION=67848b4b1cac29a05d37e51a9914ef1d53e1b358
FROM --platform=$BUILDPLATFORM golang:1.27.5-alpine3.24@sha256:73ccbb50bd7aee45389a12248d61e76f144a841429551fd6208201b535b09868 AS builder
RUN apk add --no-cache patch
ARG ALPS_REVISION
ADD https://github.com/migadu/alps.git#${ALPS_REVISION} /src
WORKDIR /src
COPY docker/alps/smtp-saves-sent.patch /tmp/smtp-saves-sent.patch
RUN patch -p1 < /tmp/smtp-saves-sent.patch
COPY docker/alps/account-picker.patch /tmp/account-picker.patch
RUN patch -p1 < /tmp/account-picker.patch
COPY internal/webmail /src/internal/mailarkywebmail
ARG TARGETOS
ARG TARGETARCH
RUN --mount=type=cache,id=mailarky-go-mod,target=/go/pkg/mod \
    --mount=type=cache,id=mailarky-go-build,target=/root/.cache/go-build \
    CGO_ENABLED=0 GOOS=$TARGETOS GOARCH=$TARGETARCH go build -trimpath -buildvcs=false \
    -ldflags="-s -w" -o /alps ./cmd/alps

FROM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e
ARG ALPS_REVISION
LABEL org.opencontainers.image.title="Alps for Mailarky" \
      org.opencontainers.image.source="https://github.com/johlo/mailarky" \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.image.revision=$ALPS_REVISION
RUN apk add --no-cache ca-certificates
COPY --from=builder /alps /alps
COPY --from=builder /src/LICENSE /usr/share/licenses/alps/LICENSE
USER 65532:65532
EXPOSE 1323
ENTRYPOINT ["/alps"]
CMD ["-config", "/etc/alps/config.toml"]
