# Security

Please report a security problem privately: open the repository's **Security** tab and choose **Report a vulnerability**. Do not put it in a public issue.

Only the latest release gets fixes.

Worth knowing before you report:

- Only `NETPLAY.BAS` uses the network, and only when somebody hosts or joins. It is a plain-text protocol without encryption or passwords. That is by design; [docs/remote-play.md](docs/remote-play.md) shows a protected route.
- The operating system shows the port as open on every interface while hosting, because QB64-PE cannot bind to one address. The program closes connections that its accept policy does not allow before it sends anything. A way around that policy is a security problem.
- The downloads are not signed for Windows or macOS. Check them with `gh attestation verify FILE --repo pueo-labs/qbarrage`.
