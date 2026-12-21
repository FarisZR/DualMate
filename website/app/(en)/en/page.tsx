import type { Metadata } from "next";
import { LandingPage } from "../../landing-page";
import { OG_IMAGE, SITE_URL } from "../../site-config";

export const metadata: Metadata = {
  title: "DualMate: The DHBW App for Your Studies | Rapla & Dualis",
  description: "Free DHBW app for students: schedule with Rapla 2.1, Dualis grades, canteen menus, dates and widgets. Download DualMate for Android.",
  alternates: { canonical: `${SITE_URL}/en`, languages: { de: SITE_URL, en: `${SITE_URL}/en`, "x-default": SITE_URL } },
  openGraph: {
    title: "DualMate: The DHBW App for Your Studies",
    description: "Free DHBW app with Rapla schedule, Dualis grades, canteen menus, important dates and Android widgets.",
    url: `${SITE_URL}/en`,
    locale: "en_US",
    alternateLocale: ["de_DE"],
    images: [{ url: OG_IMAGE, width: 1672, height: 941, alt: "DualMate DHBW app features" }],
  },
  twitter: {
    card: "summary_large_image",
    title: "DualMate: The DHBW App for Your Studies",
    description: "Free DHBW app with Rapla schedule, Dualis grades, canteen menus, important dates and Android widgets.",
    images: [OG_IMAGE],
  },
};

export default function EnglishHome() {
  return <LandingPage locale="en" />;
}
