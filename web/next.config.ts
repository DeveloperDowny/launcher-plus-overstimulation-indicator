import type { NextConfig } from "next";

const config: NextConfig = {
  redirects: async () => [ // the addresses from before the move; ?u= and ?day= are carried over
    { source: "/index.html", destination: "/", permanent: false },
    { source: "/report.html", destination: "/report", permanent: false },
    { source: "/help.html", destination: "/help", permanent: false },
  ],
  headers: async () => [{ source: "/inventory.json", headers: [{ key: "Cache-Control", value: "public, max-age=0, must-revalidate" }] }],
};
export default config;
