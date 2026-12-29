import type { Metadata, Viewport } from "next";
import "./help.css";

export const metadata: Metadata = { title: "Help - Overstimulation Launcher" };
export const viewport: Viewport = { width: "device-width", initialScale: 1 };
export default function Layout({ children }: { children: React.ReactNode }) { return <html lang="en"><body><main>{children}</main></body></html>; }
