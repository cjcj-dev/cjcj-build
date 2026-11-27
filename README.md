# cjcj-build

This repository builds and releases the Cangjie SDK. The Node.js stage drivers and native launcher are in `build/`; the ten source repositories, bootstrap SDKs and toolchains are selected by [pins.json](build/pins.json). The compiler is a separate checkout:

```sh
node build/setup.mjs sources --repos cjcj --out ../src
# Pass --source ../src/cjcj to build-compiler, build-extras and SDK tests.
```

Run **Prepare** to build native bases (one platform or all five) and the Linux CI SDK. Run **Release** with the successful Prepare run ID. Both dispatches accept `cjcj_ref`, a full commit SHA; use the same selection for both so the compiled shim matches the frontend. Release builds five host SDKs, adds cross libraries, and checks 15 relocated packages. Keep `dry_run` enabled to build without publishing. Publishing verifies the archive checksums, checks any supplied CI run against this repository's commit, and creates the tag and release here.

**Runner selection.** The default, `runner_backend: github`, uses hosted runners and requires no Google credentials. With `gcp`, Linux x64 uses `t2d-standard-32` in `asia-east1` and Linux ARM64 uses `t2a-standard-32` in `asia-southeast1`. Windows x64 uses GCP only with `gcp_windows: true`; macOS stays hosted. On `macos-15`, ARM64 stage 2 cross-compiles the macOS x64 SDK; its tools and relocated package checks run under Rosetta. Region, machine type and Spot/standard capacity are dispatch inputs. Each VM serves one job and has a 256 GB SSD. On GCP, Prepare can also produce an ARM64 CI SDK. Linux bootstrap swap is skipped on the cloud VMs.

**Configure GCP in Settings → Secrets and variables → Actions:**

| Setting | Value |
| --- | --- |
| Secret `GCP_WORKLOAD_IDENTITY_PROVIDER` | Full Google Workload Identity Federation (WIF) provider resource name. |
| Secret `GCP_SERVICE_ACCOUNT` | Email of the service account for the hosted provision and cleanup controllers. |
| Secret `RUNNER_REGISTRATION_PAT` | Fine-grained token for this repository with Administration: write (JIT runners) and Actions: read (orphan detection). |
| Variable `GCP_PROJECT_ID` | Project where the controllers create and delete VMs. Required for the GCP backend. |
| Variable `SCCACHE_GCS_BUCKET` | Optional bucket name. A nonempty `sccache_gcs_bucket` dispatch input overrides it. |
| Variable `GCP_CACHE_SERVICE_ACCOUNT` | Optional VM identity for GCS. If omitted with caching enabled, Compute Engine uses its default VM service account. |

Enable the Compute Engine API. Allow outbound HTTPS and provision regional CPU, external IP and SSD quotas on the default network. Map `attribute.repository` to `assertion.repository` in the GitHub OIDC provider and restrict trust to `attribute.repository == 'cjcj-dev/cjcj-build'`. Grant that repository principal Workload Identity User on the controller account, and the controller permissions to create, list, describe and delete instances and boot disks (for example Compute Instance Admin v1). Restrict dispatch and workflow changes to trusted maintainers.

With a bucket, grant the Linux VM identity Storage Object Admin **on that bucket**, and the controller Service Account User on that identity. The VM uses metadata credentials with a storage-only access scope and writes under the `cjcj` prefix. Without a bucket the VM has no attached service account. The registration token stays on the hosted controller; only the single-use JIT configuration goes to the guest.

Each cloud stage has a hosted teardown job, including when registration, startup or the build fails. Guests also shut down on runner exit. The hourly **Reap orphaned GCP runners** workflow runs at minute 17; it checks age (six hours), ownership and the owning workflow before deleting leftover instances and registrations. If Spot capacity interrupts a run, dispatch a new run or re-run **all jobs** to allocate fresh single-use runners.

**Local checks** (Linux, Node 24, Git, a C++ compiler, Bash, jq and system Python with PyYAML):

```bash
set -e
for f in build/*.mjs; do node --check "$f"; done
/usr/bin/python3 -c 'import pathlib,yaml; fs=list(pathlib.Path(".github/workflows").glob("*.yml")); assert len(fs)==4 and all(yaml.safe_load(f.read_text())["jobs"] for f in fs)'
for f in .github/scripts/*.sh; do bash -n "$f"; done
node --test tests/sdk_build/stages.test.mjs
```

The stage tests use a small file snapshot from the pinned cjcj commit under `tests/sdk_build/fixtures/cjcj/`. They run offline, including rendering the Linux and Windows startup templates and exercising the cleanup scripts with simulated cloud responses.
