import Link from "next/link";
import { OG_IMAGE, PLAY_STORE_URL, PRIVACY_URL, SITE_URL } from "./site-config";
import { LanguageRedirect, LanguageSwitch } from "./language-tools";

type Locale = "en" | "de";

const copy = {
  en: {
    navFeatures: "Features",
    navWidgets: "Widgets",
    navFaq: "FAQ",
    getApp: "Get DualMate",
    heroTitleStart: "Your DHBW",
    heroTitleEnd: "companion.",
    heroText: "DualMate is your all-in-one app companion for your DHBW studies, with support for the new Rapla version.",
    raplaTitle: "Ready for Rapla 2.1.",
    raplaText: "Import your DHBW Rapla calendar and see your weekly timetable with rooms, lecturers and entry details. Filter your schedule and keep access even when you are offline.",
    raplaPoints: ["New Rapla version support", "Rooms, lecturers and entry details", "Day and week views with offline access"],
    featuresTitle: "Everything you need for your DHBW studies.",
    featuresText: "Check your schedule, see what is for lunch, keep up with your grades and stay on top of important dates. All in one clean app, built by DHBW students for DHBW students. No more jumping between portals, websites and browser tabs.",
    canteenTitle: "Canteen menus and meal filters.",
    canteenText: "See daily menus for supported DHBW locations with meal names, prices, categories, notes and allergens where available. Vegetarian, vegan and no-pork filters help you find the right meal faster.",
    dualisTitle: "Keep up with your grades.",
    dualisText: "See modules, exams, credits, grades and pass status without opening Dualis in the browser every time.",
    datesTitle: "Stay on top of important dates.",
    datesText: "Keep track of study-related dates such as public holidays, exams, test weeks and special events.",
    widgetsKicker: "Android widgets",
    widgetsTitle: "Your day, right on your home screen.",
    widgetsText: "The canteen widget shows upcoming meals, while the schedule widget shows your upcoming classes. Taller widgets can display more days.",
    canteenWidgetTitle: "Canteen widget",
    canteenWidgetText: "Upcoming meals for the next days",
    scheduleWidgetTitle: "Schedule widget",
    scheduleWidgetText: "Upcoming classes across multiple days",
    appDescription: "DualMate is a free, ad-free Android app for DHBW students with new Rapla support, schedule, canteen menus, Dualis grades, important dates and home-screen widgets.",
    ctaTitle: "Built for busy DHBW days.",
    ctaText: "Fast to open, easy to read and focused on the information students need.",
    faqTitle: "Frequently asked questions.",
    faqIntro: "Quick answers about DualMate, Rapla, widgets, grades and downloading the app.",
    faqs: [
      { question: "Does DualMate support the new DHBW Karlsruhe Rapla at rapla.dhbw.de?", answer: "Yes. DualMate supports the new Rapla at rapla.dhbw.de, often called Rapla 2.1, and shows your timetable in a clear mobile view." },
      { question: "Does DualMate have home-screen widgets?", answer: "Yes. The canteen widget shows upcoming meals and the schedule widget shows upcoming classes. Taller widgets can display more days." },
      { question: "Is DualMate free?", answer: "Yes. DualMate is free to download and use." },
      { question: "Can I download DualMate from the Play Store?", answer: "Yes. DualMate is available for Android in the Google Play Store." },
      { question: "Can I see my grades in the app?", answer: "Yes. DualMate shows your Dualis modules, exams, credits, grades and pass status." },
      { question: "Does DualMate have ads?", answer: "No. DualMate does not show ads." },
    ],
    privacy: "Privacy policy",
  },
  de: {
    navFeatures: "Funktionen",
    navWidgets: "Widgets",
    navFaq: "FAQ",
    getApp: "DualMate laden",
    heroTitleStart: "Dein DHBW",
    heroTitleEnd: "Begleiter.",
    heroText: "DualMate ist dein All-in-one-Begleiter für dein DHBW-Studium, mit Unterstützung für das neue Rapla. Die DHBW-App verbindet Stundenplan, Mensa, Dualis-Noten und wichtige Termine.",
    raplaTitle: "Bereit für das neue Rapla.",
    raplaText: "Sieh deinen Wochenplan, Räume und Dozenten, öffne Einträge für Details, filtere deinen Stundenplan und greife auch offline darauf zu.",
    raplaPoints: ["Unterstützung für das neue Rapla", "Räume, Dozenten und Eintragsdetails", "Tages- und Wochenansicht mit Offline-Zugriff"],
    featuresTitle: "Alles für dein DHBW-Studium.",
    featuresText: "Check deinen Stundenplan, sieh nach, was es in der Mensa gibt, behalte deine Noten im Blick und verpass keine wichtigen Termine. Alles in einer cleanen App, gebaut von DHBW-Studierenden für DHBW-Studierende. Keine Portale, Webseiten und Browser-Tabs mehr.",
    canteenTitle: "Mensa und Essensfilter.",
    canteenText: "Check die täglichen Speisepläne unterstützter DHBW-Standorte, inklusive Namen, Preisen, Kategorien, Hinweisen und Allergenen, sofern verfügbar. Finde vegetarische, vegane und schweinefleischfreie Gerichte schneller.",
    dualisTitle: "Dualis direkt in der App.",
    dualisText: "Sieh Module, Prüfungen, Credits, Noten und Bestehensstatus direkt in der App, ohne Dualis jedes Mal im Browser öffnen zu müssen.",
    datesTitle: "Wichtige Termine im Blick.",
    datesText: "Behalte wichtige studienbezogene Termine im Blick, zum Beispiel Feiertage, Klausuren, Testwochen und besondere Events.",
    widgetsKicker: "Android-Widgets",
    widgetsTitle: "Mensa und Stundenplan auf dem Home-Screen.",
    widgetsText: "Das Mensa-Widget zeigt kommende Gerichte, während das Stundenplan-Widget deine kommenden Vorlesungen zeigt. Je höher das Widget ist, desto mehr Tage siehst du.",
    canteenWidgetTitle: "Mensa-Widget",
    canteenWidgetText: "Kommende Gerichte für die nächsten Tage",
    scheduleWidgetTitle: "Stundenplan-Widget",
    scheduleWidgetText: "Kommende Vorlesungen über mehrere Tage",
    appDescription: "DualMate ist eine kostenlose und werbefreie DHBW-App für Android mit neuem Rapla, Stundenplan, Mensaplänen, Dualis-Noten, wichtigen Terminen und Home-Screen-Widgets.",
    ctaTitle: "Für volle DHBW-Tage gemacht.",
    ctaText: "Schnell geöffnet, leicht lesbar und fokussiert auf die Infos, die Studierende wirklich brauchen.",
    faqTitle: "Häufige Fragen zur DHBW-App.",
    faqIntro: "Kurze Antworten zu Rapla, Widgets, Noten, Download und Kosten.",
    faqs: [
      { question: "Unterstützt DualMate das neue Rapla der DHBW Karlsruhe unter rapla.dhbw.de?", answer: "Ja. DualMate unterstützt das neue Rapla unter rapla.dhbw.de, oft auch Rapla 2.1 genannt, und zeigt deinen Stundenplan übersichtlich auf dem Handy." },
      { question: "Hat DualMate Home-Screen-Widgets?", answer: "Ja. Das Mensa-Widget zeigt kommende Gerichte und das Stundenplan-Widget kommende Vorlesungen. Je höher das Widget ist, desto mehr Tage siehst du." },
      { question: "Ist DualMate kostenlos?", answer: "Ja. DualMate kann kostenlos heruntergeladen und genutzt werden." },
      { question: "Kann ich DualMate im Play Store herunterladen?", answer: "Ja. DualMate ist für Android im Google Play Store verfügbar." },
      { question: "Kann ich meine Noten in der App sehen?", answer: "Ja. DualMate zeigt deine Dualis-Module, Prüfungen, Credits, Noten und den Bestehensstatus." },
      { question: "Hat DualMate Werbung?", answer: "Nein. DualMate zeigt keine Werbung." },
    ],
    privacy: "Datenschutzerklärung",
  },
} as const;

function ArrowIcon() {
  return <svg viewBox="0 0 20 20" aria-hidden="true"><path d="M4 10h11M11 6l4 4-4 4" /></svg>;
}

export function LandingPage({ locale, autoDetectLanguage = false }: { locale: Locale; autoDetectLanguage?: boolean }) {
  const text = copy[locale];
  const isGerman = locale === "de";
  const pageUrl = isGerman ? SITE_URL : `${SITE_URL}/en`;
  const screenshots = [
    `${SITE_URL}/app/schedule.png`,
    `${SITE_URL}/app/canteen.png`,
    `${SITE_URL}/app/dualis.png`,
    `${SITE_URL}/app/dates.png`,
  ];
  const featureList = isGerman
    ? [
        "Neues DHBW-Rapla mit Stundenplanfiltern und Offline-Zugriff",
        "Räume, Dozenten und Details zu Stundenplaneinträgen",
        "DHBW-Mensapläne mit vegetarischen, veganen und schweinefleischfreien Filtern",
        "Dualis-Module, Prüfungen, Credits, Noten und Bestehensstatus",
        "Wichtige DHBW-Termine und besondere Events",
        "Android-Widgets für kommende Gerichte und Vorlesungen über mehrere Tage",
      ]
    : [
        "New DHBW Rapla schedule support with filters and offline access",
        "Rooms, lecturers and schedule entry details",
        "DHBW canteen menus with vegetarian, vegan and no-pork filters",
        "Dualis modules, exams, credits, grades and pass status",
        "Important DHBW dates and events",
        "Android widgets for upcoming meals and classes across multiple days",
      ];

  const structuredData = {
    "@context": "https://schema.org",
    "@graph": [
      {
        "@type": ["SoftwareApplication", "MobileApplication"],
        "@id": `${SITE_URL}/#app`,
        name: "DualMate",
        url: pageUrl,
        downloadUrl: PLAY_STORE_URL,
        installUrl: PLAY_STORE_URL,
        sameAs: [PLAY_STORE_URL],
        image: `${SITE_URL}${OG_IMAGE}`,
        operatingSystem: "Android",
        applicationCategory: "EducationalApplication",
        applicationSubCategory: isGerman ? "DHBW App für Studierende" : "DHBW student app",
        isAccessibleForFree: true,
        inLanguage: locale,
        description: text.appDescription,
        audience: { "@type": "EducationalAudience", audienceType: isGerman ? "DHBW Studierende" : "DHBW students" },
        keywords: "DHBW App, DHBW App Studium, DHBW Studenten App, DHBW Karlsruhe App, DHBW Android App, DHBW Stundenplan App, DHBW Rapla App, Rapla 2.1 App, DHBW Dualis App, DHBW Noten App, DHBW Mensa App, DHBW Kalender App, DualMate",
        featureList,
        screenshot: screenshots,
        offers: { "@type": "Offer", price: "0", priceCurrency: "EUR", url: PLAY_STORE_URL },
      },
      {
        "@type": "WebSite",
        "@id": `${SITE_URL}/#website`,
        url: SITE_URL,
        name: "DualMate",
        alternateName: ["DualMate DHBW App", "DHBW Studenten App"],
        description: text.appDescription,
        inLanguage: ["de", "en"],
      },
      {
        "@type": "WebPage",
        "@id": `${pageUrl}#webpage`,
        url: pageUrl,
        name: isGerman ? "DualMate: Die DHBW App für dein Studium | Rapla & Dualis" : "DualMate: The DHBW App for Your Studies | Rapla & Dualis",
        description: text.appDescription,
        inLanguage: locale,
        isPartOf: { "@id": `${SITE_URL}/#website` },
        mainEntity: { "@id": `${SITE_URL}/#app` },
      },
      {
        "@type": "FAQPage",
        "@id": `${pageUrl}#faq`,
        inLanguage: locale,
        mainEntity: text.faqs.map((faq) => ({
          "@type": "Question",
          name: faq.question,
          acceptedAnswer: { "@type": "Answer", text: faq.answer },
        })),
      },
    ],
  };

  return (
    <main lang={locale}>
      {autoDetectLanguage ? <LanguageRedirect /> : null}
      <nav className="nav shell" aria-label={isGerman ? "Hauptnavigation" : "Main navigation"}>
        <Link className="brand" href={isGerman ? "/#top" : "/en#top"} aria-label="DualMate">
          <img src="/app/icon.png" alt="" />
          <strong>DualMate</strong>
        </Link>
        <div className="nav-links">
          <a href="#rapla">Rapla 2.1</a>
          <a href="#features">{text.navFeatures}</a>
          <a href="#widgets">{text.navWidgets}</a>
          <a href="#faq">{text.navFaq}</a>
        </div>
        <LanguageSwitch locale={locale} />
        <a className="nav-cta" href={PLAY_STORE_URL}>{text.getApp}<ArrowIcon /></a>
      </nav>

      <section className="hero shell" id="top">
        <div className="hero-copy">
          <img className="hero-icon" src="/app/icon.png" alt="DualMate" />
          <h1>{text.heroTitleStart} <span>{text.heroTitleEnd}</span></h1>
          <p>{text.heroText}</p>
          <a className="play-store-button" href={PLAY_STORE_URL} aria-label={text.getApp}>
            <img src="/app/google-play.svg" alt="" />
          </a>
        </div>
        <div className="screen-stage" aria-label={isGerman ? "Screenshots der DualMate-App" : "DualMate app screenshots"}>
          <figure className="phone phone-left"><img src="/app/canteen.png" alt={isGerman ? "Mensaplan in DualMate" : "Canteen menu in DualMate"} /></figure>
          <figure className="phone phone-main"><img src="/app/schedule.png" alt={isGerman ? "Wochenstundenplan in DualMate" : "Weekly schedule in DualMate"} /></figure>
          <figure className="phone phone-right"><img src="/app/dualis.png" alt={isGerman ? "Dualis-Übersicht in DualMate" : "Dualis overview in DualMate"} /></figure>
        </div>
      </section>

      <section className="rapla-section" id="rapla">
        <div className="rapla-inner shell">
          <figure className="rapla-screen">
            <img src="/app/schedule.png" alt={isGerman ? "Vollständiger Rapla-2.1-Stundenplan in DualMate" : "Full Rapla 2.1 schedule in DualMate"} />
          </figure>
          <div className="rapla-copy">
            <h2>{text.raplaTitle}</h2>
            <p>{text.raplaText}</p>
            <ul>{text.raplaPoints.map((point) => <li key={point}>{point}</li>)}</ul>
          </div>
        </div>
      </section>

      <section className="features-section shell" id="features">
        <header className="features-heading">
          <h2>{text.featuresTitle}</h2>
          <p>{text.featuresText}</p>
        </header>

        <article className="feature-row">
          <div className="feature-copy"><h3>{text.canteenTitle}</h3><p>{text.canteenText}</p></div>
          <div className="feature-visual canteen-visual">
            <figure className="app-screen"><img src="/app/canteen.png" alt={isGerman ? "DualMate-Mensaplan" : "DualMate canteen screen"} /></figure>
          </div>
        </article>

        <article className="feature-row reverse">
          <div className="feature-copy"><h3>{text.dualisTitle}</h3><p>{text.dualisText}</p></div>
          <div className="feature-visual dualis-visual">
            <figure className="app-screen screen-back"><img src="/app/exams.png" alt={isGerman ? "Prüfungsergebnisse in DualMate" : "Exam results in DualMate"} /></figure>
            <figure className="app-screen screen-front"><img src="/app/dualis.png" alt={isGerman ? "Dualis-Übersicht in DualMate" : "Dualis overview in DualMate"} /></figure>
          </div>
        </article>

        <article className="feature-row">
          <div className="feature-copy"><h3>{text.datesTitle}</h3><p>{text.datesText}</p></div>
          <div className="feature-visual dates-visual">
            <figure className="app-screen screen-back"><img src="/app/reminders.png" alt={isGerman ? "Erinnerung in DualMate" : "Class reminder in DualMate"} /></figure>
            <figure className="app-screen screen-front"><img src="/app/dates.png" alt={isGerman ? "DHBW-Termine in DualMate" : "DHBW dates in DualMate"} /></figure>
          </div>
        </article>
      </section>

      <section className="widgets-section shell" id="widgets">
        <div className="widgets-copy">
          <p className="section-kicker">{text.widgetsKicker}</p>
          <h2>{text.widgetsTitle}</h2>
          <p>{text.widgetsText}</p>
        </div>
        <div className="widgets-visual" aria-label={isGerman ? "DualMate Android-Widgets" : "DualMate Android widgets"}>
          <figure className="widget-preview widget-preview-canteen">
            <img src="/app/canteen-widget.webp" width="938" height="548" loading="lazy" decoding="async" alt={isGerman ? "DualMate Mensa-Widget mit kommenden Gerichten für mehrere Tage" : "DualMate canteen widget with upcoming meals across multiple days"} />
            <figcaption><strong>{text.canteenWidgetTitle}</strong><span>{text.canteenWidgetText}</span></figcaption>
          </figure>
          <figure className="widget-preview widget-preview-schedule">
            <img src="/app/schedule-widget.webp" width="938" height="548" loading="lazy" decoding="async" alt={isGerman ? "DualMate Stundenplan-Widget mit kommenden Vorlesungen für mehrere Tage" : "DualMate schedule widget with upcoming classes across multiple days"} />
            <figcaption><strong>{text.scheduleWidgetTitle}</strong><span>{text.scheduleWidgetText}</span></figcaption>
          </figure>
        </div>
      </section>

      <section className="faq-section shell" id="faq">
        <header className="faq-heading">
          <p className="section-kicker">FAQ</p>
          <h2>{text.faqTitle}</h2>
          <p>{text.faqIntro}</p>
        </header>
        <div className="faq-list">
          {text.faqs.map((faq) => (
            <details key={faq.question} className="faq-item">
              <summary>{faq.question}</summary>
              <p>{faq.answer}</p>
            </details>
          ))}
        </div>
      </section>

      <section className="final-cta">
        <div className="shell final-cta-inner">
          <div><h2>{text.ctaTitle}</h2><p>{text.ctaText}</p></div>
          <a className="play-store-button" href={PLAY_STORE_URL} aria-label={text.getApp}><img src="/app/google-play.svg" alt="" /></a>
        </div>
      </section>

      <footer className="footer shell">
        <div className="footer-simple">
          <Link className="brand" href={isGerman ? "/#top" : "/en#top"}><img src="/app/icon.png" alt="" /><strong>DualMate</strong></Link>
          <div className="footer-links">
            <a href={PRIVACY_URL}>{text.privacy}</a>
          </div>
        </div>
      </footer>

      <script type="application/ld+json" dangerouslySetInnerHTML={{ __html: JSON.stringify(structuredData) }} />
    </main>
  );
}
