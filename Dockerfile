# syntax=docker/dockerfile:1

FROM node:22-bookworm-slim AS web
WORKDIR /src/web
COPY web/package.json web/package-lock.json ./
RUN npm ci --no-audit --no-fund
COPY web/ ./
RUN npm run build

FROM golang:1.27.4-bookworm AS build
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download
COPY . .
COPY --from=web /src/web/dist ./web/dist
RUN CGO_ENABLED=0 GOOS=linux go build -trimpath \
    -ldflags "-s -w -X main.version=v$(cat VERSION) -X main.commit=container" \
    -o /out/rackward ./cmd/rackward

FROM debian:bookworm-slim
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates tzdata \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd --system --gid 10001 rackward \
    && useradd --system --uid 10001 --gid rackward --no-create-home rackward \
    && install -d -o rackward -g rackward -m 0750 /data
COPY --from=build --chown=rackward:rackward /out/rackward /usr/local/bin/rackward

USER rackward:rackward
EXPOSE 8080/tcp 5514/tcp 5514/udp
VOLUME ["/data"]
ENTRYPOINT ["/usr/local/bin/rackward"]
CMD ["serve", "-config", "/etc/rackward/config.yaml"]
