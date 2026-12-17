# The waas UI. The workflows run these targets too, so a check that passes
# here passes in CI.

GIT_VERSION := $(shell git describe --tags --match 'v*' --always 2>/dev/null || echo "dev")
LDFLAGS := -X main.Version=$(GIT_VERSION)

.PHONY: check fmt vet test ui ui-check build run image vuln chart-check chart manifest clean

# check is what a pull request must pass: formatted, vetted, tested.
check: vet test
	@test -z "$$(gofmt -l .)" || { echo "not formatted (run make fmt):"; gofmt -l .; exit 1; }

fmt:
	gofmt -w .

vet:
	go vet ./...

# test runs the store's PostgreSQL tests too when WAAS_UI_TEST_DATABASE_URL
# is set (CI sets it).
test:
	go test ./...

# ui builds the frontend into internal/web/dist, where waas-ui embeds it.
ui:
	cd ui && npm ci --no-audit --no-fund && npm run build

# ui-check typechecks the frontend.
ui-check:
	cd ui && npm ci --no-audit --no-fund && npm run typecheck

# build puts waas-ui, its frontend built and embedded, in bin/.
build: ui
	CGO_ENABLED=0 go build -trimpath -ldflags "-s -w $(LDFLAGS)" -o bin/waas-ui ./cmd/waas-ui

# run builds the UI and runs it here, in memory, with a key made for the
# run: PORT (default 8080); SEED=1 records sample deliveries. Ctrl-C stops it.
run: build
	@PORT="$(PORT)" SEED="$(SEED)" LOGIN="$(LOGIN)" hack/run.sh

# image builds the waas-ui image, tagged IMAGE (default waas-ui:dev).
IMAGE ?= waas-ui:dev
image:
	docker build --build-arg VERSION=$(GIT_VERSION) -t $(IMAGE) .

# vuln fails on a known vulnerability: govulncheck on the Go code, which
# reports only what the code can reach (the standard library of the Go that
# builds it included), and Trivy on the image, its base and binary, for a
# CRITICAL or HIGH finding that has a fix.
GOVULNCHECK ?= go run golang.org/x/vuln/cmd/govulncheck@v1.11.0
TRIVY ?= trivy
vuln: image
	$(GOVULNCHECK) ./...
	$(TRIVY) image --quiet --scanners vuln --severity CRITICAL,HIGH --ignore-unfixed --exit-code 1 $(IMAGE)

# chart-check lints the chart and renders it with every option on.
chart-check:
	helm lint charts/waas-ui -f charts/waas-ui/ci/test-values.yaml
	helm template waas-ui charts/waas-ui -f charts/waas-ui/ci/test-values.yaml > /dev/null

# chart packages the chart as VERSION (vX.Y.Z), its image the same release,
# into dist/.
chart:
	@test -n "$(VERSION)" || { echo "VERSION is required, such as v1.2.3"; exit 1; }
	@mkdir -p dist
	helm package charts/waas-ui --version "$(VERSION:v%=%)" --app-version "$(VERSION)" -d dist

# manifest renders the packaged chart (chart) as one file for kubectl apply,
# dist/waas-ui.yaml: in memory, its keys the Secret waas-ui-keys.
manifest: chart
	helm template waas-ui "dist/waas-ui-$(VERSION:v%=%).tgz" --set keys.secret=waas-ui-keys > dist/waas-ui.yaml

clean:
	rm -rf bin dist
