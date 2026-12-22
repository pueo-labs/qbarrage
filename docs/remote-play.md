# Playing across the internet, protected

`netplay` speaks plain text. That is right for one machine and tolerable on a home network you trust. Across the internet, anyone on the path can read and change it, so put an encrypted tunnel in front. This page describes one tested route. It uses [stunnel](https://www.stunnel.org/), a maintained TLS relay. Nothing is added to the BASIC programs, and nothing here is needed for local play.

| | plain local route | protected route |
|---|---|---|
| command for the friend | `telnet 127.0.0.1 4000` | `netplay --join 127.0.0.1:4001` through a local stunnel |
| encrypted | no | between the two relays |
| who gets in | anyone the accept policy allows | only holders of a certificate you issued |
| key agreement | none | TLS 1.3, `X25519MLKEM768` only ([RFC 10024](https://www.rfc-editor.org/info/rfc10024/)) |

```
netplay --join  ->  friend's stunnel  ===== TLS 1.3 =====  host's stunnel  ->  netplay --serve
     plain, friend's machine                internet            plain, host's side only
```

The relays end the encryption: the text is readable on the friend's machine, and between the host's relay and the game. A certificate admits a connection. It does not choose player or watcher: the game does that, as on the local route, and names in the game prove nothing.

## Set it up

Both sides need stunnel 5.74 or later running with OpenSSL 3.5 or later (`stunnel -version` shows both). An older one stops with an error about the unknown group. It does not fall back.

1. **Host, certificates:** in an empty private folder run `sh make-certs.sh your.host.name ann bo` with the script from [tools/protected/](../tools/protected/). It makes a private CA, the host's certificate and one folder per friend, valid for 30 days (`DAYS=7` in front changes that). Keep `ca.key` and `host.key` to yourself. The relay does not need `ca.key`: between uses, keep it somewhere that is not reachable from the network. On Windows the script cannot restrict file access, so choose a folder only you can open. Give each friend the three files in their own folder in a way you trust.
2. **Host, relay:** put [host.conf](../tools/protected/host.conf) next to the certificates, set `GAMEHOST`, and run `stunnel host.conf`. Open only port 4433 to the outside.
3. **Host, game:** keep port 4000 unreachable from other devices, as described below.
4. **Friend:** put [friend.conf](../tools/protected/friend.conf) next to your three files, set `HOSTNAME` in both places, run `stunnel friend.conf`, then `netplay --join 127.0.0.1:4001`.

### Let someone in later, or shut someone out

- **Add:** in the same folder run `sh make-certs.sh --add cy` and give Cy the new folder. The host relay keeps running. The CA itself still ends 30 days after you made it, and every certificate with it.
- **Remove:** there is no revocation list here. A certificate works until it expires, as long as the host trusts the CA that issued it. To shut one friend out, run the script in a new empty folder for everyone who stays, hand out the new folders and restart the host relay with the new files.

The script never overwrites a CA or a friend's folder, because replacing the CA locks everyone out.

## Keep the raw port closed

QB64-PE can only listen on all network interfaces ([research](research.md)). The game closes connections its policy does not allow, but the operating system still answers on port 4000. Only something outside the program can close it:

- **Tested:** the game runs in a container on an internal network it shares only with the relay, without published ports. Set `GAMEHOST` to its name and start it with `--lan`, because the relay is then another machine to the game.
- **Not tested here:** game and relay on one machine, `GAMEHOST` set to `127.0.0.1`, and a firewall rule that blocks inbound port 4000. Check it from another device before you rely on it.

If you can do neither, play locally. Do not use `--internet` with the tunnel: it opens the raw port to everyone.

## What is checked

`node test/protected/run.mjs build/netplay` builds throwaway containers with one-day certificates and removes them afterwards. CI runs it on Linux. It shows that:

- a player and a watcher receive exactly the same lines on the local and the protected route for the same seed and throws;
- a friend added later gets in with their own certificate, and the certificate script refuses to overwrite what exists;
- the friend's container cannot open the raw game port, while the relay can;
- the connection uses TLS 1.3 with `X25519MLKEM768`;
- a host from another CA, a host with another name, a host without the hybrid group and a friend without a certificate are all refused. In each case the client receives nothing and the game sees no connection, so there is no silent retry in plain text.

It does not test a real internet path, a router, stunnel on Windows or macOS, or certificate renewal and withdrawal.
