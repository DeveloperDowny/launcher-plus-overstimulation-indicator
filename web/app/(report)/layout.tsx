import type { Metadata, Viewport } from "next";
import "./report.css";

export const metadata: Metadata = { title: "Day Report" };
export const viewport: Viewport = { width: "device-width", initialScale: 1, themeColor: "#1a1a19" };
export default function Layout({ children }: { children: React.ReactNode }) { return <html lang="en"><body>{children}</body></html>; }
