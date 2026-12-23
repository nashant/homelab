# crowdsec

CrowdSec AppSec (a WAF) for `public-traefik`. The Traefik plugin
([crowdsec-bouncer-traefik-plugin](https://github.com/maxlerebourg/crowdsec-bouncer-traefik-plugin))
sends each request on a protected route to the `appsec` pod, which answers allow or block.

The pod has no local API of its own. It reports to the CrowdSec on OPNsense. An IP that trips two
different rules within about a minute gets a 4 h ban there, and the firewall bouncer enforces it.

- **Protected routes:** those with the middleware `traefik-crowdsec-appsec@kubernetescrd`. Today that
  is Home Assistant's public ingress only.
- **Not covered:** Plex on 32400, a raw TCP route.
- **Failure mode:** open. Requests pass uninspected when the pod is down or the API key is not
  accepted, which includes a key it cannot check because OPNsense is unreachable.
- **Plugin loading:** from an image volume, not the Traefik plugin catalog, so a Traefik restart does
  not download it. If the plugin does not load, the new Traefik pod exits and a rollout leaves the old
  one serving.

## One-time setup

Do this before merging. Without the bouncer key, the new `public-traefik` pod cannot start.

1. **Listen address.** Under Services > CrowdSec > Settings, set LAPI listen address to `172.16.0.1`
   and apply. The OPNsense plugin points the firewall's own agent and bouncer at the same address.
2. **Firewall rule.** On the interface that receives pod traffic, allow TCP from `172.30.0.0/16` to
   `172.16.0.1` port 8080.
3. **Credentials.** In a root shell on OPNsense, with two different random values. Keep
   `-f /dev/null`, so that `cscli` does not write these credentials over the firewall's own.

   ```sh
   cscli machines add k3s-appsec --password '<agent-password>' -f /dev/null
   cscli bouncers add k3s-traefik -k '<bouncer-key>'
   ```

4. **SSM.** Store them (eu-west-2, SecureString) as `/k8s/crowdsec/agent-password` and
   `/k8s/crowdsec/bouncer-key`.

## Check it

From outside the LAN, `https://homeassistant.nashes.uk/.env` returns 403, and `cscli alerts list` on
OPNsense shows `crowdsecurity/vpatch-env-access`. A second, different exploit within a minute bans the
IP. Undo a ban with `cscli decisions delete --ip <ip>`.
