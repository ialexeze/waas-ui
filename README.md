# The waas UI

A page for the delivery records produced by [waas](https://github.com/intentd/waas). It shows what each environment runs now, deliveries per day, the vulnerabilities an image scan reported, each service's history, and recent deliveries with their commit, image and run.

The UI is one way to consume the records sent by `waas deliver`. After each delivery that changed something or failed, waas POSTs a JSON record to the endpoint configured in `waas.yaml` ([record format](https://github.com/intentd/waas/blob/main/docs/reference/environment.md#recording-deliveries)). The UI stores those records and makes them browsable. Any endpoint that accepts the POST can consume them; the UI is optional.

## Point waas at it

```yaml
# waas.yaml
dashboards:
  deliveries:
    name: waas
    url: https://waas.example.com/api/record
```

The UI responds to each record with a link to its service page, which the delivery summary and notice can link to. A pipeline authenticates with an API key (`WAAS_API_KEY`) or its CI's OIDC token, using `waas` as the audience ([Who may record](docs/configuration.md#who-may-record)).

## Try it

```sh
make run SEED=1   # runs on :8080, in memory, with sample deliveries, and prints a key to record with
```

## Install it

```sh
helm install waas-ui oci://ghcr.io/ialexeze/charts/waas-ui --version 1.2.3 -f values.yaml
```

Or, without Helm, in memory, with keys from the Secret `waas-ui-keys`:

```sh
kubectl create secret generic waas-ui-keys --from-literal=ci="$(openssl rand -hex 32)"
kubectl apply -f https://github.com/ialexeze/waas-ui/releases/download/v1.2.3/waas-ui.yaml
```

Without a database, deliveries are kept in memory and lost when the UI restarts. Configure PostgreSQL (`database` in the chart) to keep a history. The chart's [`values.yaml`](charts/waas-ui/values.yaml) lists every option, and [Configuring the waas UI](docs/configuration.md) covers flags, sign-in, API keys, OIDC and its API.

## Develop

`make check` (what CI runs), `make build` (`bin/waas-ui`, with the frontend built in), `make image`, `make chart-check`.

For the frontend, run `npm run dev` in `ui/`: Vite proxies `/api` to the backend.