FROM --platform=$BUILDPLATFORM golang:1.27.5-alpine3.24@sha256:73ccbb50bd7aee45389a12248d61e76f144a841429551fd6208201b535b09868 AS builder
WORKDIR /src
COPY go.mod go.sum ./
RUN --mount=type=cache,id=mailarky-go-mod,target=/go/pkg/mod go mod download
COPY cmd ./cmd
COPY internal ./internal
ARG TARGETOS
ARG TARGETARCH
ARG VERSION=devel
ARG REVISION
RUN --mount=type=cache,id=mailarky-go-mod,target=/go/pkg/mod \
    --mount=type=cache,id=mailarky-go-build,target=/root/.cache/go-build \
    CGO_ENABLED=0 GOOS=$TARGETOS GOARCH=$TARGETARCH go build -trimpath -buildvcs=false \
    -ldflags="-s -w -X github.com/johlo/mailarky/internal/sandbox.version=${VERSION} -X github.com/johlo/mailarky/internal/sandbox.revision=${REVISION}" \
    -o /mailarky ./cmd/mailarky

FROM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e
ARG VERSION=devel
ARG REVISION
LABEL org.opencontainers.image.title="Mailarky" \
      org.opencontainers.image.description="SMTP and IMAP test server with isolated accounts and programmable failures" \
      org.opencontainers.image.source="https://github.com/johlo/mailarky" \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.image.version=$VERSION \
      org.opencontainers.image.revision=$REVISION
RUN apk add --no-cache ca-certificates
COPY --from=builder /mailarky /mailarky
COPY LICENSE /usr/share/licenses/mailarky/LICENSE
# Public test fixtures, not production credentials.
COPY --chmod=0444 testdata/tls/server.crt testdata/tls/server.key /certs/
RUN chmod 0755 /certs
USER 65532:65532
EXPOSE 1025 1993 8026
HEALTHCHECK --interval=2s --timeout=3s --retries=15 --start-period=5s --start-interval=250ms \
  CMD wget -q -O /dev/null "http://127.0.0.1:${MAILARKY_HTTP_PORT:-8026}/healthz" || exit 1
ENTRYPOINT ["/mailarky"]
