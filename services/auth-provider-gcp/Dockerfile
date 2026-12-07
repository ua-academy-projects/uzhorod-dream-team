FROM golang:1.27-alpine@sha256:70bd7ddea8b6cbe5d6943cde279d6b67feb10cc924fb9100d1d8757c1575b280 AS build
ARG COMMIT
RUN apk add --no-cache git
WORKDIR /src
RUN test -n "$COMMIT" && git init -q . && git remote add origin https://github.com/kubernetes/cloud-provider-gcp \
    && git fetch -q --depth 1 origin "$COMMIT" && git checkout -q FETCH_HEAD && test "$(git rev-parse HEAD)" = "$COMMIT"
RUN --mount=type=cache,target=/go/pkg/mod --mount=type=cache,target=/root/.cache/go-build \
    CGO_ENABLED=0 GOOS=linux GOARCH=amd64 GOTOOLCHAIN=local \
    go build -trimpath -ldflags "-s -w" -o /out/auth-provider-gcp ./cmd/auth-provider-gcp

FROM scratch
COPY --from=build /out/auth-provider-gcp /auth-provider-gcp
