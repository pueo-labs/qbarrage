#!/usr/bin/env node
// Test tooling only. Measure complete records seen by a protocol v1 spectator.
import net from "node:net";
import { pathToFileURL } from "node:url";
import { performance } from "node:perf_hooks";

export function timingTrace(ready = () => {}) {
  let buffer = "", events = 0, bytes = 0, spectator = false, pingMs = null;
  let shot = null, impact = false, scored = false;
  const throws = [];
  return (chunk, elapsedMs) => {
    bytes += chunk.length;
    if (bytes > 1024 * 1024) throw new Error("trace exceeds 1 MiB");
    events++;
    const lines = (buffer + chunk.toString("latin1")).split("\n");
    buffer = lines.pop();
    if (buffer.length > 121) throw new Error("oversized partial line");
    for (const raw of lines) {
      const line = raw.replace(/\r$/, "");
      if (line.length > 120) throw new Error("oversized record");
      if (line === "SPEC") spectator = true;
      if (line === "PONG" && spectator && pingMs === null) {
        pingMs = elapsedMs;
        ready();
      }
      if (line.startsWith("SHOT ")) {
        if (!spectator || shot) throw new Error("unexpected SHOT");
        shot = { shotMs: elapsedMs, shotEvent: events };
        impact = scored = false;
      }
      if (shot && line.startsWith("IMPACT ")) impact = true;
      if (shot && line.startsWith("SCORE ")) scored = true;
      const bye = line.startsWith("BYE ");
      if (shot && (line.startsWith("TURN ") || bye)) {
        if (!impact) throw new Error("missing IMPACT");
        throws.push({
          ...shot, endEvent: events, gapMs: elapsedMs - shot.shotMs,
          end: bye ? "match" : scored ? "round" : "turn",
        });
        shot = null;
      }
      if (bye) {
        if (line !== "BYE match complete" || throws.at(-1)?.end !== "match" || pingMs === null) {
          throw new Error("incomplete match");
        }
        return { pingMs, events, throws };
      }
    }
  };
}

export function checkCoalescedTrace(report, opts = {}) {
  const maxOverhead = opts.maxOverhead ?? 4;
  if (!report || !Array.isArray(report.throws) || report.throws.length === 0) {
    throw new Error("coalescing check requires at least one completed throw");
  }
  let splitThrows = 0;
  let maxEventSpan = 0;
  for (let i = 0; i < report.throws.length; i++) {
    const t = report.throws[i];
    const span = t.endEvent - t.shotEvent;
    if (span > maxEventSpan) maxEventSpan = span;
    if (span !== 0) {
      splitThrows++;
      throw new Error(
        `throw ${i + 1} split across TCP data events (${t.shotEvent} -> ${t.endEvent}, end=${t.end}): ${JSON.stringify(report)}`
      );
    }
  }
  const maxEvents = report.throws.length + maxOverhead;
  if (report.events > maxEvents) {
    throw new Error(
      `expected at most one TCP data event per tick (<= ${maxEvents}), got ${report.events}: ${JSON.stringify(report)}`
    );
  }
  return {
    splitThrows,
    maxEventSpan,
    events: report.events,
    throwCount: report.throws.length,
    maxEvents,
  };
}

export function watchTiming(host, port, ready = () => {}) {
  return new Promise((resolve, reject) => {
    const trace = timingTrace(ready);
    let start = 0;
    const socket = net.createConnection({ host, port }, () => {
      start = performance.now();
      socket.write("WATCH\nPING\n");
    });
    const timer = setTimeout(() => socket.destroy(new Error("match timeout")), 60000);
    socket.on("data", (chunk) => {
      try {
        const report = trace(chunk, performance.now() - start);
        if (report) {
          resolve(report);
          socket.destroy();
        }
      } catch (error) {
        socket.destroy(error);
      }
    });
    socket.on("error", reject);
    socket.on("close", () => {
      clearTimeout(timer);
      reject(new Error("connection closed before match completion"));
    });
  });
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const [, , host, port] = process.argv;
  if (!host || !/^\d+$/.test(port) || +port < 1 || +port > 65535) {
    console.error("Usage: node test/turn_gap.mjs HOST PORT");
    process.exitCode = 2;
  } else {
    try {
      const report = await watchTiming(host, +port, () => console.error("Ready for the player"));
      console.log(JSON.stringify(report));
    } catch (error) {
      console.error(error.message);
      process.exitCode = 1;
    }
  }
}
