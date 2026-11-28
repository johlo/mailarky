# Build Alps v1.1.2 from source for ARM64 support.
ARG ALPS_REVISION=cbb3307dbf7b25293b758ac84f167ad9921b52eb
FROM --platform=$BUILDPLATFORM golang:1.27.4-alpine3.24@sha256:70bd7ddea8b6cbe5d6943cde279d6b67feb10cc924fb9100d1d8757c1575b280 AS builder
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

FROM alpine:3.24@sha256:f59abe656b692d901e184be3445e084786602108599d2a51d229c0f5a48c71bf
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
