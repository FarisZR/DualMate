import type { Metadata } from "next";
import "../globals.css";
import { sharedMetadata } from "../shared-metadata";

export const metadata: Metadata = {
  ...sharedMetadata,
  title: "DualMate – Your DHBW App | Rapla & Dualis",
  description: "Free DHBW app for students: schedule with Rapla 2.1, Dualis grades, canteen menus, dates and widgets. Download DualMate for Android.",
};

export default function EnglishLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  return (
    <html lang="en">
      <head>
        <meta name="theme-color" content="#fff8f7" />
        <script src="https://ry.remal.org/api/script.js" data-site-id="2ce5390f4aef" defer />
      </head>
      <body>{children}</body>
    </html>
  );
}
