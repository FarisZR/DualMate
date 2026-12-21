"use client";

import Link from "next/link";
import { useEffect } from "react";

const LANGUAGE_KEY = "dualmate-language";

export function LanguageRedirect() {
  useEffect(() => {
    const savedLanguage = window.localStorage.getItem(LANGUAGE_KEY);
    if (savedLanguage === "de" || savedLanguage === "en") {
      if (savedLanguage === "en") window.location.replace("/en");
      return;
    }

    const languages = navigator.languages?.length ? navigator.languages : [navigator.language];
    const prefersGerman = languages.some((language) => language.toLowerCase().startsWith("de"));
    if (!prefersGerman) window.location.replace("/en");
  }, []);

  return null;
}

export function LanguageSwitch({ locale }: { locale: "de" | "en" }) {
  function rememberLanguage(language: "de" | "en") {
    window.localStorage.setItem(LANGUAGE_KEY, language);
  }

  return (
    <div className="language-switch" aria-label={locale === "de" ? "Sprache" : "Language"}>
      <Link className={locale === "de" ? "active" : ""} href="/" lang="de" aria-current={locale === "de" ? "page" : undefined} onClick={() => rememberLanguage("de")}>DE</Link>
      <span>/</span>
      <Link className={locale === "en" ? "active" : ""} href="/en" lang="en" aria-current={locale === "en" ? "page" : undefined} onClick={() => rememberLanguage("en")}>EN</Link>
    </div>
  );
}
