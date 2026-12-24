import { useRef, useState } from "react";
import type { Delivery, Vulnerability } from "./api";

// Trivy's severities, most severe first.
const severities = ["CRITICAL", "HIGH", "MEDIUM", "LOW", "UNKNOWN"];

const severity = (v: Vulnerability) => (severities.includes(v.severity) ? v.severity : "UNKNOWN");

// web is url when it's a web address: it comes from whoever recorded.
const web = (url?: string) => (url && /^https?:\/\//i.test(url) ? url : undefined);

// Vulnerabilities is a delivery's scan findings, a count per severity, which
// opens the list of them; nothing when the record has none.
export function Vulnerabilities({ d }: { d: Delivery }) {
  const [open, setOpen] = useState(false);
  const dialog = useRef<HTMLDialogElement>(null);
  const findings = d.vulnerabilities ?? [];
  if (!findings.length) return null;
  const all = findings.flatMap((f) => f.vulnerabilities ?? []).sort((a, b) => severities.indexOf(severity(a)) - severities.indexOf(severity(b)));
  const counts = severities.map((s) => [s, all.filter((v) => severity(v) === s).length] as const).filter(([, n]) => n);
  return (
    <>
      <button
        className="sevs"
        title="Show the vulnerabilities"
        onClick={() => {
          setOpen(true);
          dialog.current?.showModal();
        }}
      >
        {counts.map(([s, n]) => (
          <span key={s} className={`sev sev-${s}`}>
            {n} {s.toLowerCase()}
          </span>
        ))}
        {!counts.length && <span className="sev sev-UNKNOWN">findings</span>}
      </button>
      <dialog ref={dialog} onClose={() => setOpen(false)} aria-label={"Vulnerabilities of " + d.service}>
        {/* The rows are drawn only while open: there can be thousands. */}
        {open && (
          <>
            <div className="card-head">
              <h2>
                {d.service} <span className="muted small">{d.environment} · {d.image_tag}</span>
              </h2>
              <button className="link" onClick={() => dialog.current?.close()}>
                Close
              </button>
            </div>
            {findings.map((f, i) => (
              <p key={i} className="small">
                <strong>{f.on_violation === "deny" ? "❌ Denied" : "⚠️ Warning"}</strong> {f.message}
              </p>
            ))}
            <div className="table-wrap">
              <table>
                <thead>
                  <tr>
                    <th>Severity</th>
                    <th>Vulnerability</th>
                    <th>Package</th>
                    <th>Installed</th>
                    <th>Fixed in</th>
                  </tr>
                </thead>
                <tbody>
                  {all.map((v, i) => (
                    <tr key={i}>
                      <td>
                        <span className={`sev sev-${severity(v)}`}>{severity(v).toLowerCase()}</span>
                      </td>
                      <td>
                        {web(v.url) ? (
                          <a href={web(v.url)} target="_blank" rel="noreferrer">
                            {v.id}
                          </a>
                        ) : (
                          v.id
                        )}
                      </td>
                      <td>{v.package}</td>
                      <td>
                        <code>{v.installed}</code>
                      </td>
                      <td>{v.fixed ? <code>{v.fixed}</code> : <span className="muted">no fix yet</span>}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </>
        )}
      </dialog>
    </>
  );
}
