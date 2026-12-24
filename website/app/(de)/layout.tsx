import type { Metadata } from "next";
import "../globals.css";
import { sharedMetadata } from "../shared-metadata";

export const metadata: Metadata = {
  ...sharedMetadata,
  title: "DualMate – Deine DHBW-App | Rapla & Dualis",
  description: "Kostenlose DHBW App für Studierende: Stundenplan mit Rapla 2.1, Dualis-Noten, Mensaplan, Termine und Widgets. Jetzt für Android laden.",
};

export default function GermanLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  return (
    <html lang="de">
      <head>
        <meta name="theme-color" content="#fff8f7" />
        <script src="https://ry.remal.org/api/script.js" data-site-id="2ce5390f4aef" defer />
      </head>
      <body>{children}</body>
    </html>
  );
}
