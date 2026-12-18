# Changelog

## [0.3.1](https://github.com/VallejoM/kade/compare/v0.3.0...v0.3.1) (2026-12-18)


### Bug Fixes

* **grafana:** give the Kade folder a fixed uid so a new cluster can sync its dashboards ([#69](https://github.com/VallejoM/kade/issues/69)) ([b37a18a](https://github.com/VallejoM/kade/commit/b37a18ae79dfa6c7cb9a14b19cdc1147fc301258))

## [0.3.0](https://github.com/VallejoM/kade/compare/v0.2.0...v0.3.0) (2026-12-18)


### Features

* **gateway:** deploy agentgateway with the inference extension ([#21](https://github.com/VallejoM/kade/issues/21)) ([d3d7eeb](https://github.com/VallejoM/kade/commit/d3d7eeb3fecfb7624a4d63e4984310b4f6c5f6e3)), closes [#8](https://github.com/VallejoM/kade/issues/8)
* **gateway:** tag gateway spans and metrics with the tenant from the API key ([#31](https://github.com/VallejoM/kade/issues/31)) ([a0c55a4](https://github.com/VallejoM/kade/commit/a0c55a453d91cf110ade731df5d24cd9617a5933))
* **gateway:** trace every tenant request and log its tenant ([#39](https://github.com/VallejoM/kade/issues/39)) ([d85833f](https://github.com/VallejoM/kade/commit/d85833fd59c0f732552db03f18a2f5e719d275eb))
* **inference:** accept model server traffic only from the gateway and test isolation from pods ([#40](https://github.com/VallejoM/kade/issues/40)) ([e24af12](https://github.com/VallejoM/kade/commit/e24af121423f41ed79864820e37ceef401ccca2f))
* **inference:** route kade-default through an InferencePool with the llm-d endpoint picker ([#23](https://github.com/VallejoM/kade/issues/23)) ([8cade66](https://github.com/VallejoM/kade/commit/8cade66c96a72ec5f3160f05555c305af310fdb5))
* **observability:** export gateway and simulator telemetry to Grafana Cloud through Alloy ([#34](https://github.com/VallejoM/kade/issues/34)) ([72e9fa5](https://github.com/VallejoM/kade/commit/72e9fa5ef4df83e04925163a41528199a50720b8))
* **observability:** per-tenant gateway dashboard and platform alerts in Grafana Cloud ([#37](https://github.com/VallejoM/kade/issues/37)) ([755b59c](https://github.com/VallejoM/kade/commit/755b59c1ac2ca7e8892e8da9e2342c4bd7b8f24f))
* **tenants:** render each tenant file into a namespace, network policy, route and gateway policy ([#25](https://github.com/VallejoM/kade/issues/25)) ([cc3ec13](https://github.com/VallejoM/kade/commit/cc3ec1360bd1f566db11b046e98a148d781695fb))
* **tenants:** run placeholder workloads for load and sre that call the gateway with their own keys ([#41](https://github.com/VallejoM/kade/issues/41)) ([2d665b5](https://github.com/VallejoM/kade/commit/2d665b5aa5bd81cb8be1396935b180156c7e81a3))
* **tenants:** validate tenant files when the chart renders, not only in CI ([#42](https://github.com/VallejoM/kade/issues/42)) ([febb74e](https://github.com/VallejoM/kade/commit/febb74e75989d03464db5639932ecbbacbd4d03e))


### Bug Fixes

* **evals:** use the v0.1.0 provider name mistral and pin the GenAI conventions ([#51](https://github.com/VallejoM/kade/issues/51)) ([1f8d0c4](https://github.com/VallejoM/kade/commit/1f8d0c43d963a07ce63165c5997ff0394d11df53))
* **gitops:** add Argo CD health checks for agentgateway policies and backends ([#54](https://github.com/VallejoM/kade/issues/54)) ([f681109](https://github.com/VallejoM/kade/commit/f681109e74dd49a918433b99024198db57fed28b))
* **smoke:** pass the key to curl through a file in the trace checks too ([#56](https://github.com/VallejoM/kade/issues/56)) ([c52eb90](https://github.com/VallejoM/kade/commit/c52eb9000882125dd780277b1b541a40b78adb3d))
* **tenants:** drop maxConcurrentRequests, which nothing enforces ([#28](https://github.com/VallejoM/kade/issues/28)) ([00926f1](https://github.com/VallejoM/kade/commit/00926f11ac3742a4515e3d251af3bc1d3689b08b))
* **tenants:** reject tenant names that end with a hyphen ([#52](https://github.com/VallejoM/kade/issues/52)) ([26ce5fd](https://github.com/VallejoM/kade/commit/26ce5fdf935c4c38681a09687f97270287c46245))

## [0.2.0](https://github.com/VallejoM/kade/compare/v0.1.0...v0.2.0) (2026-12-14)


### Features

* **chaos:** validate scenarios against a schema and test schemas with invalid fixtures ([b28746c](https://github.com/VallejoM/kade/commit/b28746c6c3cb83e57499b64e77c52e1321d1c7a6))
* **evals:** closed taxonomy and typed evidence matchers in incident labels ([4778f7b](https://github.com/VallejoM/kade/commit/4778f7bb07030f035ab2e4460277601154d00292))
* **gitops:** bootstrap Argo CD and the local app-of-apps ([6eeafbd](https://github.com/VallejoM/kade/commit/6eeafbdf6e227be72d3be75e3218b9613f9ea098))
* **gitops:** deploy the commit under test from a parametrised root ([d6e721a](https://github.com/VallejoM/kade/commit/d6e721a4b4aa96ceebc5cef74d11d450ddc19b83)), closes [#28](https://github.com/VallejoM/kade/issues/28)
* **gitops:** install Gateway API and Inference Extension CRDs ([7a6044f](https://github.com/VallejoM/kade/commit/7a6044f3dce9f647033519ebd23acd0113a2abe0))
* **tenants:** enforce tenant budgets in tokens and report EUR ([db26763](https://github.com/VallejoM/kade/commit/db26763a5d22a99fecbe8fb16a0207023fdc9b62))

## 0.1.0 (2026-12-11)

### Features

* **local:** create the kind cluster with just up and just down ([e1f7270](https://github.com/VallejoM/kade/commit/e1f7270a17c50eb2427d5d5def6b0624d09a2a26))
