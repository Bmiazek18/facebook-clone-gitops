# Key Transparency deployment

This chart adds the AKD key directory, a proof-checking auditor, and an append-only witness. It is intentionally disabled by default. The `directoryOnly` bootstrap mode starts only the directory so its initial head can be pinned before either signer is allowed to trust it.

## Important trust boundary

The chart runs all three services in the same Kubernetes cluster and under the same cluster operator. That gives the app a production deployment shape, but it does **not** make the auditor and witness independent operators. For stronger protection, run the auditor and witness in separate accounts or under separate operators, then configure the frontend with those services' HTTPS URLs and separately pinned public keys. This repository does not provision those external operators.

## Provision Vault values

Generate fresh values on a trusted workstation in the app repository:

```sh
node backend/key-transparency-auditor/generate-keys.mjs
```

The command prints one internal token, two private Ed25519 seeds, and two public keys. Keep the token and private seeds out of Git, CI logs, shell history, and frontend settings. Enter them in Vault's `secret` KV v2 mount:

```sh
vault kv put secret/backend-runtime-secrets KT_INTERNAL_TOKEN='<generated token>'
vault kv put secret/key-transparency-directory-secrets KT_INTERNAL_TOKEN='<same generated token>'
vault kv put secret/key-transparency-auditor-secrets KT_AUDITOR_SIGNING_KEY_HEX='<auditor seed>'
vault kv put secret/key-transparency-witness-secrets KT_WITNESS_SIGNING_KEY_HEX='<witness seed>'
```

The `backend-runtime-secrets` path already contains other app secrets. Use `vault kv patch secret/backend-runtime-secrets KT_INTERNAL_TOKEN='<same generated token>'` so those fields remain. Do not paste the example placeholders literally.

## Bootstrap and pin the initial directory head

1. Make sure the three Key Transparency images have been built and published by the app repository's deploy workflow. Its GitOps update step sets immutable SHA tags in `charts/backend/values.yaml`.
2. Set `keyTransparency.directoryOnly: true` and leave `keyTransparency.enabled: false` in `charts/backend/values.yaml`. Sync the backend Argo CD application. The directory uses the persistent claim `key-transparency-directory-data`.
3. Read `GET /v1/head` from inside the cluster, for example with `kubectl -n apps port-forward svc/key-transparency-service 8091:8091`, then `curl http://127.0.0.1:8091/v1/head`.
4. Verify and preserve the returned epoch, root hash, and VRF public key through a trusted channel independent of the cluster. Enter them as `keyTransparency.trustedInitialEpoch`, `keyTransparency.trustedInitialRootHash`, and `keyTransparency.trustedInitialVrfPublicKey` in the GitOps values.
5. Add the generated **public** auditor and witness keys to `charts/frontend/values.yaml` as `keyTransparency.auditorPublicKey` and `keyTransparency.witnessPublicKey`. Keep the signing seeds only in Vault. The expected encoding is base64 as printed by the generator.
6. Set `keyTransparency.directoryOnly: false` and `keyTransparency.enabled: true`. Sync backend and frontend. The backend chat service receives the directory URL and internal token; the browser reaches only the read-only auditor and witness routes via `https://api.lab-bm.com/key-transparency/...`.

The frontend is configured to fail closed (`required: true`): with missing keys, invalid signatures, or unavailable services, it must not claim verification succeeded. Keep all three persistent claims. Restoring a directory or signer from a backup that rolls state back requires independent checkpoint review before traffic resumes.

## Production caveat

Publishing images and syncing Argo CD deploys services; it does not by itself complete trusted bootstrap or provide independent auditing. Do not enable the full chart until the Vault values and genesis pin are in place. Do not treat this implementation as a substitute for an external security review or as equivalent to Messenger's deployed system.
