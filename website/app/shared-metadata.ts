import type { Metadata } from "next";
import { SITE_URL } from "./site-config";

export const sharedMetadata: Metadata = {
  metadataBase: new URL(SITE_URL),
  applicationName: "DualMate",
  category: "education",
  keywords: [
    "DHBW App",
    "DHBW App Studium",
    "DHBW Studenten App",
    "DHBW Karlsruhe App",
    "DHBW Android App",
    "DHBW Stundenplan App",
    "DHBW Rapla App",
    "Rapla 2.1 App",
    "DHBW Dualis App",
    "DHBW Noten App",
    "DHBW Mensa App",
    "DHBW Kalender App",
    "DualMate",
  ],
  openGraph: {
    siteName: "DualMate",
    type: "website",
  },
  robots: {
    index: true,
    follow: true,
    googleBot: { index: true, follow: true, "max-image-preview": "large", "max-snippet": -1, "max-video-preview": -1 },
  },
  icons: { icon: "/app/icon.png", shortcut: "/app/icon.png", apple: "/app/icon.png" },
};
