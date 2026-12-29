import help from "@/content/help.json"; // shared with the Android app; entries marked "only" are for one of the two
import inventory from "@/public/inventory.json";

type Entry = string | { text: string; only?: string };
const forWeb = (list: Entry[] = []) => list.filter((x) => typeof x === "string" || x.only !== "android").map((x) => (typeof x === "string" ? x : x.text));
const html = (text: string) => ({ dangerouslySetInnerHTML: { __html: text } }); // our own text, with <strong>, <em> and <code> only

export default function Page() {
  const weights = Object.values(inventory.activities).sort((a, b) => b.weight - a.weight);
  const [tldr, ...sections] = help.sections as { title: string; paragraphs?: Entry[]; items?: Entry[] }[];
  return <>
    <p><a href="/">&larr; Back to the app</a></p>
    <h1>Help, notes &amp; assumptions</h1>
    <div className="card tldr"><strong>{tldr.title}</strong>{forWeb(tldr.paragraphs).map((t, i) => <p key={i} {...html(t)} />)}</div>
    {sections.map((s) => <div key={s.title}><h2>{s.title}</h2><div className="card"><ul>{forWeb(s.items).map((t, i) => <li key={i} {...html(t)} />)}</ul></div></div>)}
    <h2>Current weights</h2>
    <div className="card">
      <p className="muted">Higher means more overstimulating.</p>
      <table><thead><tr><th>Activity</th><th>Weight</th></tr></thead><tbody>{weights.map((a) => <tr key={a.label}><td>{a.label}</td><td>{a.weight}</td></tr>)}</tbody></table>
    </div>
    <p className="muted">Based loosely on <em>The Highly Sensitive Person</em> by Elaine N. Aron. Not affiliated with the author or publisher.</p>
  </>;
}
