# Builds the modified REST API from the fork and drops it into the official
# signal-cli-rest-api image, which already contains signal-cli and its native libraries.
ARG BASE_VERSION=0.102

FROM golang:1.26-trixie AS build
ARG FORK_REPO=https://github.com/domesticatedviking/signal-cli-rest-api
ARG FORK_REF=recovery-key-and-setup-ui
RUN git clone --depth 1 --branch "${FORK_REF}" "${FORK_REPO}" /src
WORKDIR /src/src
RUN go build -o /out/signal-cli-rest-api main.go

FROM bbernhard/signal-cli-rest-api:${BASE_VERSION}
COPY --from=build /out/signal-cli-rest-api /usr/bin/signal-cli-rest-api
# The upstream image runs as signal-api. The add-on starts as root so it can
# prepare /config; the services then drop to signal-api themselves.
USER root
COPY rootfs/ /
ENV SIGNAL_CLI_CONFIG_DIR=/config
LABEL io.hass.type="addon" io.hass.name="Signal Messenger (Recovery Key)"
