# PorTLS

Device enrolment for mutual TLS on public-traefik. A device opens
`https://portls.nashes.uk` on the LAN, signs in, and downloads a client
certificate. PorTLS adds that certificate to the bundle public-traefik trusts.
Revoking a device removes its certificate from the bundle.

The service and its design are in https://github.com/nashant/portls. This
directory is only how it runs here.

## Who can enrol

Whoever can use the page can give a device standing access to the public hosts,
so the page is the security boundary.

- **LAN only:** the Ingress is on private-traefik, and the NetworkPolicy admits
  only private-traefik.
- **Cognito login:** the oauth2-proxy middleware is in front. PorTLS refuses any
  request without `X-Auth-Request-Email`.
- **Same-origin POSTs only:** the session cookie covers every `nashes.uk` host,
  so a POST must carry `Origin: https://portls.nashes.uk`.
- **RBAC:** `get` and `update` on the one Secret. PorTLS cannot create Secrets.

## The bundle and its placeholder

The bundle is Secret `traefik-public/client-certs`, key `ca.crt`. It is in
`traefik-public` because Traefik reads a TLSOption's `clientAuth` Secrets from
the TLSOption's own namespace.

Flux creates the Secret once with one placeholder certificate and then leaves it
alone (`kustomize.toolkit.fluxcd.io/ssa: IfNotPresent`). The placeholder keeps
the bundle from being empty: Traefik rejects a TLSOption whose bundle is empty,
and a rejected `default` option closes every public host.

The placeholder authenticates nobody, whoever holds its key: it expired in 1970
and is not valid for client authentication. To check it:

    kubectl -n traefik-public get secret client-certs -o jsonpath='{.data.ca\.crt}' \
      | base64 -d | openssl x509 -noout -subject -dates -ext extendedKeyUsage

If the Secret is deleted, Flux makes it again with only the placeholder, and
every device has to enrol again.

## Turning mutual TLS on

PorTLS only maintains the bundle. public-traefik uses it once the `default`
TLSOption in `platform/traefik/public-default.tlsoption.yaml` names it:

    clientAuth:
      secretNames: [client-certs]
      clientAuthType: VerifyClientCertIfGiven

Add that only after the Secret exists in the cluster. With
`VerifyClientCertIfGiven` a device without a certificate still gets in, so it is
safe to run while devices enrol. `RequireAndVerifyClientCert` shuts out every
device without one.

## Revoking

Revoke on the page. Traefik reloads the bundle and refuses new connections from
that certificate. A connection that is already open stays open until it closes.

Without the page: edit `ca.crt` in the Secret and delete the certificate's PEM
block. Do not leave the key empty.
