# pascal

[Pascal](https://github.com/pascalorg/editor) 3D editor at `https://pascal.nashes.uk` (LAN/VPN), with
its MCP server at `/mcp`. HTTPS is the point: WebXR ("Enter VR" on a Quest) refuses plain HTTP.

One pod, one replica, two containers on one Longhorn volume:

- `app`: upstream's image. `PASCAL_ADMIN_PASSWORD` turns its login on.
- `mcp`: `image/Dockerfile`, upstream's MCP bundle from the npm package `@pascal-app/cli`. Upstream
  has no image for it. It opens the SQLite file directly and has no remote mode, so it must share
  the editor's pod. The open editor page picks up its edits live.

Both must run the same Pascal version. To upgrade, change both images together, and take a Longhorn
snapshot first.

The `door-panels` init container patches two of the editor's browser files so negative panel depths
draw inset doors (`door-panels.js`). The file names and code are specific to 1.0.6: after an upgrade
it fails and the pod does not start until the patch and its mounts are updated or removed. Browsers
cache those files for a year, so clear the site's cached files after changing the patch.

## First deployment

1. Image:
   ```
   cd gitops/apps/pascal/image
   docker build -t registry.nashes.uk/pascal-mcp:1.0.6-1 . && docker push registry.nashes.uk/pascal-mcp:1.0.6-1
   ```
2. Secrets, SSM SecureStrings. Load each without echoing it:
   ```
   put() { aws --profile home-cluster --region eu-west-2 ssm put-parameter \
     --type SecureString --name "/k8s/pascal/$1" --value "file://$2"; }
   put admin-password <file>   # the login password
   put mcp-token <file>        # openssl rand -hex 32
   ```
   No trailing newline in the files (`printf %s`). The pod reads them at start, so restart it after
   a change.
3. Merge; Flux deploys an empty editor.
4. Data: `KUBE_CONTEXT=home ./import.sh`. It can run again; each run replaces the cluster's data and
   keeps the old copy on the volume in `previous-<timestamp>`. It stops if the cluster copy has
   newer edits than the local one.

## MCP client

```
claude mcp add --scope user --transport http pascal https://pascal.nashes.uk/mcp \
  --header "Authorization: Bearer <mcp-token>"
```

This replaces the local `pascal mcp connect` entry. Sessions live in the pod's memory, so clients
must reconnect after a restart.
