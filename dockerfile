# Alpine Linux existing base image, container = Lunix Alpine 3.20 + telegraf binary
FROM alpine:3.20

RUN apk add --no-cache ca-certificates
#Trusted SSL certificates are required for the telegraf binary to be able to send data to InfluxDB Cloud securely over HTTPS.

# copy the patched telegraf binary you built
COPY telegraf /usr/bin/telegraf

# default config location used by telegraf
ENTRYPOINT ["/usr/bin/telegraf"]