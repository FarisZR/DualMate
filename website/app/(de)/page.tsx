import type { Metadata } from "next";
import { LandingPage } from "../landing-page";
import { OG_IMAGE, SITE_URL } from "../site-config";

export const metadata: Metadata = {
  title: "DualMate – Deine DHBW-App | Rapla & Dualis",
  description: "Kostenlose DHBW App für Studierende: Stundenplan mit Rapla 2.1, Dualis-Noten, Mensaplan, Termine und Widgets. Jetzt für Android laden.",
  alternates: { canonical: SITE_URL, languages: { de: SITE_URL, en: `${SITE_URL}/en`, "x-default": SITE_URL } },
  openGraph: {
    title: "DualMate – Deine DHBW-App",
    description: "Kostenlose DHBW App mit Rapla-Stundenplan, Dualis-Noten, Mensaplan, Terminen und Android-Widgets.",
    url: SITE_URL,
    locale: "de_DE",
    alternateLocale: ["en_US"],
    images: [{ url: OG_IMAGE.de, width: 1672, height: 941, alt: "Funktionen der DualMate DHBW-App" }],
  },
  twitter: {
    card: "summary_large_image",
    title: "DualMate – Deine DHBW-App",
    description: "Kostenlose DHBW App mit Rapla-Stundenplan, Dualis-Noten, Mensaplan, Terminen und Android-Widgets.",
    images: [OG_IMAGE.de],
  },
};

export default function Home() {
  return <LandingPage locale="de" autoDetectLanguage />;
}
