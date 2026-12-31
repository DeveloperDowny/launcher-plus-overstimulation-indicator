import type { Metadata, Viewport } from "next";
import "./launcher.css";

// Each page is its own root layout: the three have separate styles, and moving between them is a full page load, as before.
export const metadata: Metadata = { title: "Overstimulation Launcher" };
export const viewport: Viewport = { width: "device-width", initialScale: 1, themeColor: "#1f2937" };
export default function Layout({ children }: { children: React.ReactNode }) {
  return <html lang="en"><body><main><noscript><div className="card">This app needs JavaScript enabled.</div></noscript>{children}</main></body></html>;
}
