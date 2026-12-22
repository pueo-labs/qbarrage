#!/usr/bin/env node
// Qualifies the protected remote route (tools/protected) in throwaway
// containers. Needs Docker and a Linux build of netplay:
//   node test/protected/run.mjs build/netplay
// Networks: "den" holds the game and the relay; "street" holds the relay and
// the friend. Everything is removed at the end.
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, "..", "..");
const netplay = path.resolve(process.argv[2] ?? path.join(root, "build", "netplay"));
const id = `qbroute${process.pid}`;
const IMAGE = "qbarrage-route";
const HOST = "rooftop.test";
const made = [];

const docker = (args, { input, ok = true } = {}) => {
  const r = spawnSync("docker", args, { encoding: "utf8", input, timeout: 300000 });
  if (r.error) throw r.error;
  if (ok && r.status !== 0) throw new Error(`docker ${args.join(" ")}\n${r.stdout}${r.stderr}`);
  return { code: r.status, out: r.stdout + r.stderr };
};
const box = (name, network, extra = []) => {
  docker(["run", "-d", "--name", `${id}-${name}`, "--network", `${id}-${network}`, ...extra, IMAGE, "sleep", "600"]);
  made.push(`${id}-${name}`);
};
const sh = (name, script, opts) => docker(["exec", "-i", `${id}-${name}`, "bash", "-c", script], opts);
const put = (name, file, text) => sh(name, `mkdir -p "$(dirname ${file})" && cat > ${file}`, { input: text });
const check = (cond, what, detail = "") => {
  if (!cond) throw new Error(`${what}\n${detail}`);
  console.log(`[ok] ${what}`);
};
const waitPort = (name, port) => sh(name, `for i in $(seq 100); do grep -qi ":${port.toString(16).padStart(4, "0")} .* 0A " /proc/net/tcp /proc/net/tcp6 && exit 0; sleep .1; done; exit 1`);
const text = (p) => fs.readFileSync(path.join(root, p), "utf8").replace(/\r\n/g, "\n");
const HYBRID = "curves = X25519MLKEM768";

function relay(name, dir, conf, port) {
  put(name, `${dir}/relay.conf`, conf);
  sh(name, `cd ${dir} && (stunnel relay.conf > relay.log 2>&1 &)`);
  waitPort(name, port);
}

// One watcher and one player; the watcher is admitted first
function match(name, host, port) {
  const r = sh(name, `bash /play.sh watch ${host} ${port} > /w.log & for i in $(seq 100); do grep -q SPEC /w.log && break; sleep .1; done; bash /play.sh play ${host} ${port} > /p.log; sleep 1; kill %1; cat /p.log; echo =====; cat /w.log`).out;
  const [player, watcher] = r.split("=====\n");
  return { player, watcher };
}

try {
  docker(["build", "-q", "-t", IMAGE, here]);
  docker(["network", "create", "--internal", `${id}-den`]);
  docker(["network", "create", "--internal", `${id}-street`]);
  for (const [name, net] of [["local", "den"], ["game", "den"], ["relay", "den"], ["friend", "street"]]) box(name, net);
  docker(["network", "connect", "--alias", HOST, `${id}-street`, `${id}-relay`]);
  for (const name of ["local", "game"]) docker(["cp", netplay, `${id}-${name}:/netplay`]);
  for (const name of ["local", "friend"]) put(name, "/play.sh", text("test/protected/play.sh"));

  // Certificates: ours, and a stranger's CA for the same name
  const certs = text("tools/protected/make-certs.sh");
  put("relay", "/make-certs.sh", certs);
  sh("relay", `mkdir -p /ours /stranger && cd /ours && DAYS=1 sh /make-certs.sh ${HOST} ann && DAYS=1 sh /make-certs.sh --add bo && cd /stranger && DAYS=1 sh /make-certs.sh ${HOST} eve`);
  const sums = () => sh("relay", "cd /ours && find . -type f | sort | xargs sha256sum").out;
  const kept = sums();
  for (const [args, reason] of [[`${HOST} cy`, /exists; a new CA/], ["--add ann", /ann already exists/], ["--add ../x", /friend's name/], ["--add cy cy", /listed twice/], ["--add Cy cy", /listed twice/], [HOST, /usage/]]) {
    const r = sh("relay", `cd /ours && sh /make-certs.sh ${args}`, { ok: false });
    check(r.code !== 0 && reason.test(r.out) && sums() === kept, `make-certs refuses "${args}" and changes nothing`, r.out);
  }
  const broken = sh("relay", "cd /ours && mkdir /fake && printf '#!/bin/sh\\nexit 1\\n' > /fake/openssl && chmod +x /fake/openssl && PATH=/fake:$PATH sh /make-certs.sh --add cy", { ok: false });
  check(broken.code !== 0 && sums() === kept && sh("relay", "test ! -e /ours/cy", { ok: false }).code === 0, "make-certs takes back a half-made friend", broken.out);
  const give = (from, to) => {
    for (const f of ["ca.pem", "friend.pem", "friend.key"]) put("friend", `${to}/${f}`, sh("relay", `cat ${from}/${f}`).out);
  };
  give("/ours/ann", "/ours");
  give("/ours/bo", "/bo");
  give("/stranger/eve", "/stranger");

  // The same match on the plain local route and on the protected route
  const serve = "--serve 4000 --seed 42424 --vs-ai 2 --keep-alive";
  sh("local", `chmod +x /netplay; (/netplay ${serve} > /game.log 2>&1 &)`);
  sh("game", `chmod +x /netplay; (/netplay ${serve} --lan > /game.log 2>&1 &)`);
  waitPort("local", 4000);
  waitPort("game", 4000);
  const hostConf = text("tools/protected/host.conf").replace("GAMEHOST", `${id}-game`);
  const friendConf = text("tools/protected/friend.conf").replaceAll("HOSTNAME", HOST);
  relay("relay", "/ours", hostConf, 4433);
  relay("friend", "/ours", friendConf, 4001);

  const gameIp = docker(["inspect", "-f", "{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}", `${id}-game`]).out.trim();
  const reach = (from, host, port) => sh(from, `timeout 4 bash -c 'exec 3<>/dev/tcp/${host}/${port}'`, { ok: false }).code === 0;
  check(reach("relay", gameIp, 4000), "control: the relay reaches the raw game port");
  check(!reach("friend", gameIp, 4000) && !reach("friend", HOST, 4000), "the friend's device cannot reach the raw game port");

  const plain = match("local", "127.0.0.1", 4000);
  const safe = match("friend", "127.0.0.1", 4001);
  const shots = (plain.player.match(/^SHOT/gm) ?? []).length;
  check(shots >= 4 && plain.watcher.includes("SPEC") && plain.watcher.includes("IMPACT"), `plain local route: player and watcher saw ${shots} throws`, plain.player + plain.watcher);
  check(plain.player === safe.player && plain.watcher === safe.watcher, "protected route: player and watcher received exactly the same lines", `${plain.player}\n--- protected\n${safe.player}\n${safe.watcher}`);

  const probe = (group) => sh("friend", `cd /ours; echo | timeout 8 openssl s_client -connect ${HOST}:4433 -CAfile ca.pem -cert friend.pem -key friend.key -verify_hostname ${HOST} -verify_return_error -groups ${group} -tls1_3 -brief 2>&1`, { ok: false });
  const good = probe("X25519MLKEM768");
  check(/Protocol version: TLSv1\.3/.test(good.out) && /group: X25519MLKEM768/.test(good.out), "negotiated TLSv1.3 with X25519MLKEM768", good.out);
  const old = probe("X25519");
  check(old.code !== 0 && /handshake failure/i.test(old.out), "the relay refuses a friend without the hybrid group", old.out);

  // Each refusal: the player's side gets nothing, and the game hears nothing
  const heard = () => sh("game", "cat /game.log").out;
  let port = 4010;
  const tryRoute = (dir, conf) => {
    port++;
    relay("friend", `${dir}/try${port}`, conf.replace("accept = 127.0.0.1:4001", `accept = 127.0.0.1:${port}`).replace(/= (ca|friend)\.(pem|key)/g, `= ${dir}/$1.$2`), port);
    const before = heard();
    const got = sh("friend", `timeout 6 bash -c 'exec 3<>/dev/tcp/127.0.0.1/${port}; IFS= read -r -t 5 l <&3; echo "GOT:$l"'`, { ok: false }).out;
    return { got, quiet: heard() === before, log: sh("friend", `cat ${dir}/try${port}/relay.log`).out };
  };
  const refused = (what, reason, r) => check(!r.got.includes("HELLO") && r.quiet && reason.test(r.log), `refused: ${what}`, `${r.got}\nquiet=${r.quiet}\n${r.log}`);

  // Another relay with the classic group only, otherwise identical
  sh("relay", "mkdir -p /classic && cp /ours/*.pem /ours/*.key /classic/");
  relay("relay", "/classic", hostConf.replace("accept = 4433", "accept = 4434").replace(HYBRID, "curves = X25519"), 4434);
  const classic = friendConf.replace(":4433", ":4434");
  const open = tryRoute("/ours", friendConf);
  check(open.got.includes("HELLO") && !open.quiet, "control: the good route answers, and the game logs the visit", `${open.got}\nquiet=${open.quiet}\n${open.log}\n${heard()}`);
  check(tryRoute("/bo", friendConf).got.includes("HELLO"), "a friend added later gets in with their own certificate");
  check(tryRoute("/ours", classic.replace(HYBRID, "curves = X25519")).got.includes("HELLO"), "control: the classic relay works for a classic friend");
  refused("a host without the hybrid group", /alert handshake failure|handshake_failure|handshake failure/i, tryRoute("/ours", classic));
  refused("a host from an unknown CA", /certificate verify failed|CERT: Pre-verification error/i, tryRoute("/stranger", friendConf));
  refused("a host with another name", /certificate verify failed|No matching host name|subject checks failed/i, tryRoute("/ours", friendConf.replace(`checkHost = ${HOST}`, "checkHost = other.test")));
  refused("a friend without a certificate", /certificate required|alert/i, tryRoute("/ours", friendConf.replace(/^(cert|key) = .*\n/gm, "")));

  const versions = sh("relay", "stunnel -version 2>&1 | grep -E '^stunnel|OpenSSL' | head -3").out.trim().replace(/\n/g, "; ");
  console.log(`[info] ${versions}`);
  console.log("[info] plaintext exists only between netplay and its own relay, on each side");
  console.log("PROTECTED ROUTE TESTS PASS");
} catch (e) {
  console.error(`PROTECTED ROUTE TESTS FAIL: ${e.message}`);
  process.exitCode = 1;
} finally {
  if (made.length) docker(["rm", "-f", ...made], { ok: false });
  docker(["network", "rm", `${id}-den`, `${id}-street`], { ok: false });
}
