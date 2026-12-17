# The waas-ui image: the frontend built, embedded in the Go binary, on
# distroless: make image.

FROM node:22-alpine AS frontend
WORKDIR /src/ui
COPY ui/package.json ui/package-lock.json ./
RUN npm ci --no-audit --no-fund
COPY ui/ ./
RUN mkdir -p ../internal/web/dist && npm run build

FROM golang:1.27-alpine AS build
ARG VERSION=dev
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download
COPY cmd/ cmd/
COPY internal/ internal/
COPY --from=frontend /src/internal/web/dist/ internal/web/dist/
RUN CGO_ENABLED=0 go build -trimpath -ldflags "-s -w -X main.Version=${VERSION}" -o /waas-ui ./cmd/waas-ui

FROM gcr.io/distroless/static-debian12:nonroot
# Links the package on ghcr.io to the repository, so the release workflow's
# token may push it.
LABEL org.opencontainers.image.source=https://github.com/ialexeze/waas-ui
LABEL org.opencontainers.image.description="The waas UI: every delivery on record"
LABEL org.opencontainers.image.licenses=Apache-2.0
COPY --from=build /waas-ui /waas-ui
EXPOSE 8080
ENTRYPOINT ["/waas-ui"]
