# syntax=docker/dockerfile:1

FROM --platform=$BUILDPLATFORM golang:1.22-alpine AS build

# Install CA certificates for the final scratch image.
RUN apk add --no-cache ca-certificates tzdata \
    && adduser -D -H -u 10001 appuser

WORKDIR /src

# Cache dependencies separately from application code.
COPY go.mod go.sum ./
RUN go mod download

COPY . .

ARG TARGETOS
ARG TARGETARCH
ARG TARGETVARIANT

# Build a static binary suitable for a scratch image.
RUN CGO_ENABLED=0 GOOS=${TARGETOS:-linux} GOARCH=${TARGETARCH} \
    GOARM=${TARGETVARIANT#v} \
    go build -trimpath -ldflags='-s -w -extldflags "-static"' -o /out/ll-weather-server .

FROM scratch

# TLS root certificates (needed for outbound HTTPS API calls).
COPY --from=build /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/ca-certificates.crt
# Zoneinfo for correct local time handling.
COPY --from=build /usr/share/zoneinfo /usr/share/zoneinfo
# Minimal passwd/group files so we can run as a non-root user.
COPY --from=build /etc/passwd /etc/passwd
COPY --from=build /etc/group /etc/group

WORKDIR /app

COPY --chown=10001:10001 --from=build /out/ll-weather-server /app/ll-weather-server
COPY --chown=10001:10001 static /app/static

# Run as non-root.
USER 10001:10001

EXPOSE 3000

# Config files (config.json, api_keys.json) are expected in /app and should be
# provided at runtime (e.g. via bind mounts or Docker secrets).
ENTRYPOINT ["/app/ll-weather-server"]
