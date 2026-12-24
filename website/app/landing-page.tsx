import { Campuses } from "./campuses";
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
    heroBadge: "Free · Ad-free · Android",
    heroTitleStart: "Your DHBW",
    heroTitleEnd: "companion.",
    heroText: "Check your next class, today’s menu and your Dualis grades in one free, ad-free Android app for DHBW students.",
    raplaKicker: "Timetable",
    raplaTitle: "One timetable for all your courses.",
    raplaText: "Combine timetables from different groups. Add the lab you attend with another group, hide modules you’ve finished and rename classes so you recognise them at a glance.",
    raplaPoints: ["Rapla 2.1, Dualis and iCal", "Notifications for changes and tomorrow’s classes", "Day and week views with offline access"],
    featuresTitle: "Between lectures.",
    featuresText: "Check lunch on the way out of class, look up an exam result or see what’s coming up next. On tablets and unfolded phones, switch sections using the side navigation.",
    canteenBadge: "Canteen",
    canteenTitle: "Canteen menus and meal filters.",
    canteenText: "See daily menus for supported DHBW locations with meal names, prices, categories, notes and allergens where available. Vegetarian, vegan and no-pork filters help you find the right meal faster.",
    dualisBadge: "Dualis",
    dualisTitle: "Keep up with your grades.",
    dualisText: "See modules, exams, credits, grades and pass status without opening Dualis in the browser every time.",
    datesBadge: "Dates & reminders",
    datesTitle: "Stay on top of important dates.",
    datesText: "Find exams and holidays in Dates. Open a class in your timetable to set a reminder for one session or the whole series.",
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
    faqIntro: "How to set up your timetable, choose a campus and find the right app.",
    faqs: [
      { question: "How do I get my DHBW Karlsruhe timetable on Android?", answer: "Copy your course’s calendar link from rapla.dhbw.de. Choose Rapla during setup in DualMate, paste the link and continue. Once loaded, your timetable is available offline." },
      { question: "Does DualMate work in Mannheim or Stuttgart?", answer: "Yes for canteen menus. Timetables depend on your course. If you have a direct iCal subscription link, choose iCal during setup and paste it there. We haven’t verified every course in Mannheim or Stuttgart." },
      { question: "Are there in-app purchases?", answer: "All features are free. The current Android app has no checkout or paid upgrades." },
      { question: "Is there an iPhone version?", answer: "DualMate is currently available only for Android." },
      { question: "Is DualMate the successor to the DHBW Studenten App?", answer: "DualMate is an independent fork of the open-source DHBW Studenten App by Benedikt Kolb (Bennik2000). The original project is no longer maintained. DualMate supports the new Rapla 2.1." },
      { question: "Is this DualMate: Dual Space & Clone?", answer: "No. Use the Google Play link on this page. The DHBW app’s package ID is com.fariszr.dualmate." },
      { question: "Does DualMate support the new DHBW Karlsruhe Rapla at rapla.dhbw.de?", answer: "Yes. DualMate supports the new Rapla at rapla.dhbw.de, often called Rapla 2.1, and shows your timetable in a clear mobile view." },
      { question: "Which DHBW campuses does DualMate support?", answer: "Canteen menus cover Karlsruhe, Heilbronn (CAS), Mannheim, Mosbach, Stuttgart, Ravensburg, Villingen-Schwenningen, Lörrach, Horb, Heidenheim and Friedrichshafen. Timetables use your own Rapla, Dualis or iCal source." },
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
    heroBadge: "Kostenlos · Werbefrei · Android",
    heroTitleStart: "Dein DHBW",
    heroTitleEnd: "Begleiter.",
    heroText: "Wann beginnt die nächste Vorlesung? Was gibt’s in der Mensa? Sind die Noten da? DualMate zeigt dir alles in einer kostenlosen, werbefreien DHBW-App für Android.",
    raplaKicker: "Stundenplan",
    raplaTitle: "Deine Kurse. Dein Stundenplan.",
    raplaText: "Kombiniere Stundenpläne aus mehreren Kursen. Nimm das Labor aus dem Parallelkurs dazu, blende abgeschlossene Module aus und gib Vorlesungen eigene Namen.",
    raplaPoints: ["Rapla 2.1, Dualis und iCal", "Benachrichtigungen bei Änderungen und für den nächsten Tag", "Tages- und Wochenansicht mit Offline-Zugriff"],
    featuresTitle: "Zwischen zwei Vorlesungen.",
    featuresText: "Schau nach der Vorlesung auf den Mensaplan, prüfe deine Noten oder wirf einen Blick auf die nächsten Termine. Auf Tablets und aufgeklappten Foldables wechselst du über die seitliche Navigation den Bereich.",
    canteenBadge: "Mensa",
    canteenTitle: "Mensa und Essensfilter.",
    canteenText: "Check die täglichen Speisepläne unterstützter DHBW-Standorte, inklusive Namen, Preisen, Kategorien, Hinweisen und Allergenen, sofern verfügbar. Finde vegetarische, vegane und schweinefleischfreie Gerichte schneller.",
    dualisBadge: "Dualis",
    dualisTitle: "Dualis direkt in der App.",
    dualisText: "Sieh Module, Prüfungen, Credits, Noten und Bestehensstatus direkt in der App, ohne Dualis jedes Mal im Browser öffnen zu müssen.",
    datesBadge: "Termine & Erinnerungen",
    datesTitle: "Wichtige Termine im Blick.",
    datesText: "Unter Termine findest du Klausuren und Feiertage. Öffne eine Vorlesung im Stundenplan und stell eine Erinnerung für einen einzelnen Termin oder die ganze Reihe ein.",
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
    faqIntro: "So richtest du deinen Stundenplan ein und findest die passende App für deinen Standort.",
    faqs: [
      { question: "Wie bekomme ich meinen Stundenplan der DHBW Karlsruhe aufs Handy?", answer: "Kopiere den Kalenderlink deines Kurses auf rapla.dhbw.de. Wähle beim Einrichten von DualMate Rapla aus, füge den Link ein und gehe weiter. Nach dem Laden kannst du den Plan auch offline ansehen." },
      { question: "Funktioniert DualMate in Mannheim oder Stuttgart?", answer: "Ja, für die Mensapläne. Der Stundenplan hängt von deinem Kurs ab. Hast du einen direkten iCal-Abolink, wähle beim Einrichten iCal aus und füge ihn ein. Wir haben nicht alle Kurse in Mannheim und Stuttgart geprüft." },
      { question: "Gibt es In-App-Käufe?", answer: "Alle Funktionen sind kostenlos. In der aktuellen Android-App gibt es weder einen Kaufdialog noch kostenpflichtige Upgrades." },
      { question: "Gibt es DualMate fürs iPhone?", answer: "DualMate gibt es derzeit nur für Android." },
      { question: "Ist DualMate der Nachfolger der DHBW Studenten App?", answer: "DualMate ist eine unabhängige Weiterentwicklung der quelloffenen DHBW Studenten App von Benedikt Kolb (Bennik2000). Das ursprüngliche Projekt wird nicht mehr gepflegt. DualMate unterstützt das neue Rapla 2.1." },
      { question: "Ist das DualMate: Dual Space & Clone?", answer: "Nein. Nutze den Google-Play-Link auf dieser Seite. Die Paket-ID der DHBW-App lautet com.fariszr.dualmate." },
      { question: "Unterstützt DualMate das neue Rapla der DHBW Karlsruhe unter rapla.dhbw.de?", answer: "Ja. DualMate unterstützt das neue Rapla unter rapla.dhbw.de, oft auch Rapla 2.1 genannt, und zeigt deinen Stundenplan übersichtlich auf dem Handy." },
      { question: "Welche DHBW-Standorte unterstützt DualMate?", answer: "Mensapläne gibt es für Karlsruhe, Heilbronn (CAS), Mannheim, Mosbach, Stuttgart, Ravensburg, Villingen-Schwenningen, Lörrach, Horb, Heidenheim und Friedrichshafen. Für den Stundenplan wählst du deine eigene Quelle aus Rapla, Dualis oder iCal." },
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
  const screen = (name: string) => `/app/${locale}/${name}.webp`;
  const screenshots = ["schedule", "customize", "canteen", "dualis", "exams", "dates", "reminders"]
    .map(name => SITE_URL + screen(name));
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
        alternateName: ["DualMate – Deine DHBW-App", "DualMate DHBW"],
        availableOnDevice: "Android",
        downloadUrl: PLAY_STORE_URL,
        installUrl: PLAY_STORE_URL,
        sameAs: [PLAY_STORE_URL],
        image: `${SITE_URL}${OG_IMAGE[locale]}`,
        operatingSystem: "Android",
        applicationCategory: "EducationalApplication",
        applicationSubCategory: isGerman ? "DHBW App für Studierende" : "DHBW student app",
        isAccessibleForFree: true,
        inLanguage: locale,
        description: text.appDescription,
        audience: { "@type": "EducationalAudience", audienceType: isGerman ? "DHBW Studierende" : "DHBW students" },
        keywords: "DHBW App, DHBW App Studium, DHBW Studenten App, DHBW Karlsruhe App, DHBW Android App, DHBW Stundenplan App, DHBW Rapla App, Rapla 2.1 App, DHBW Dualis App, DHBW Noten App, DHBW Mensa App, DHBW Kalender App, DualMate",
        featureList: [...featureList, text.raplaText, ...text.raplaPoints],
        screenshot: screenshots,
        offers: { "@type": "Offer", price: "0", priceCurrency: "EUR", url: PLAY_STORE_URL },
      },
      {
        "@type": "WebSite",
        "@id": `${SITE_URL}/#website`,
        url: SITE_URL,
        name: "DualMate",
        alternateName: ["DualMate DHBW App", "DualMate – Deine DHBW-App"],
        description: text.appDescription,
        inLanguage: ["de", "en"],
      },
      {
        "@type": "WebPage",
        "@id": `${pageUrl}#webpage`,
        url: pageUrl,
        name: isGerman ? "DualMate – Deine DHBW-App | Rapla & Dualis" : "DualMate – Your DHBW App | Rapla & Dualis",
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
      <header className="nav-bar">
        <nav className="nav shell" aria-label={isGerman ? "Hauptnavigation" : "Main navigation"}>
          <Link className="brand" href={isGerman ? "/#top" : "/en#top"} aria-label="DualMate">
            <img src="/app/icon.png" alt="" />
            <strong>DualMate</strong>
          </Link>
          <div className="nav-links">
            <a href="#rapla">Rapla 2.1</a>
            <a href="#features">{text.navFeatures}</a>
            <a href="#widgets">{text.navWidgets}</a>
            <a href="#campus">{isGerman ? "Standorte" : "Campuses"}</a>
            <a href="#faq">{text.navFaq}</a>
          </div>
          <LanguageSwitch locale={locale} />
          <a className="nav-cta" href={`${PLAY_STORE_URL}&referrer=utm_source%3Dwebsite`}>{text.getApp}<ArrowIcon /></a>
        </nav>
      </header>

      <section className="hero shell" id="top">
        <div className="hero-copy">
          <div className="hero-header">
            <img className="hero-icon" src="/app/icon.png" alt="DualMate" />
            <span className="hero-badge">{text.heroBadge}</span>
          </div>
          <h1>{text.heroTitleStart} <span>{text.heroTitleEnd}</span></h1>
          <p>{text.heroText}</p>
          <a className="play-store-button" href={`${PLAY_STORE_URL}&referrer=utm_source%3Dwebsite`} aria-label={text.getApp}>
            <img src="/app/google-play.svg" alt="" />
          </a>
        </div>
        <div className="screen-stage" aria-label={isGerman ? "Screenshots der DualMate-App" : "DualMate app screenshots"}>
          <figure className="phone phone-left"><img src={screen("canteen")} width="540" height="1200" alt={isGerman ? "Mensaplan in DualMate" : "Canteen menu in DualMate"} /></figure>
          <figure className="phone phone-main"><img src={screen("schedule")} width="540" height="1200" alt={isGerman ? "Wochenstundenplan in DualMate" : "Weekly schedule in DualMate"} /></figure>
          <figure className="phone phone-right"><img src={screen("dualis")} width="540" height="1200" alt={isGerman ? "Dualis-Übersicht in DualMate" : "Dualis overview in DualMate"} /></figure>
        </div>
      </section>

      <section className="rapla-section" id="rapla">
        <div className="rapla-inner shell">
          <figure className="rapla-screen">
            <img loading="lazy" decoding="async" src={screen("customize")} width="540" height="1200" alt={isGerman ? "Module für den Stundenplan auswählen" : "Selecting modules for the timetable"} />
          </figure>
          <div className="rapla-copy">
            <p className="section-kicker">{text.raplaKicker}</p>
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
          <div className="feature-copy">
            <span className="feature-pill feature-pill-canteen">{text.canteenBadge}</span>
            <h3>{text.canteenTitle}</h3>
            <p>{text.canteenText}</p>
          </div>
          <div className="feature-visual canteen-visual">
            <figure className="app-screen"><img loading="lazy" decoding="async" src={screen("canteen")} width="540" height="1200" alt={isGerman ? "DualMate-Mensaplan" : "DualMate canteen screen"} /></figure>
          </div>
        </article>

        <article className="feature-row reverse">
          <div className="feature-copy">
            <span className="feature-pill feature-pill-dualis">{text.dualisBadge}</span>
            <h3>{text.dualisTitle}</h3>
            <p>{text.dualisText}</p>
          </div>
          <div className="feature-visual dualis-visual">
            <figure className="app-screen screen-back"><img loading="lazy" decoding="async" src={screen("exams")} width="540" height="1200" alt={isGerman ? "Prüfungsergebnisse in DualMate" : "Exam results in DualMate"} /></figure>
            <figure className="app-screen screen-front"><img loading="lazy" decoding="async" src={screen("dualis")} width="540" height="1200" alt={isGerman ? "Dualis-Übersicht in DualMate" : "Dualis overview in DualMate"} /></figure>
          </div>
        </article>

        <article className="feature-row">
          <div className="feature-copy">
            <span className="feature-pill feature-pill-dates">{text.datesBadge}</span>
            <h3>{text.datesTitle}</h3>
            <p>{text.datesText}</p>
          </div>
          <div className="feature-visual dates-visual">
            <figure className="app-screen screen-back"><img loading="lazy" decoding="async" src={screen("reminders")} width="540" height="1200" alt={isGerman ? "Erinnerung in DualMate" : "Class reminder in DualMate"} /></figure>
            <figure className="app-screen screen-front"><img loading="lazy" decoding="async" src={screen("dates")} width="540" height="1200" alt={isGerman ? "DHBW-Termine in DualMate" : "DHBW dates in DualMate"} /></figure>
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

      <Campuses german={isGerman} />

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

      <section className="faq-section shell" id="vergleich">
        <header className="faq-heading">
          <p className="section-kicker">{isGerman ? "Vergleich" : "Comparison"}</p>
          <h2>{isGerman ? "Welche DHBW-App passt zu dir?" : "Which DHBW app fits your needs?"}</h2>
          <p>{isGerman ? "DualMate ist ein unabhängiges studentisches Projekt. Welche Dienste du nutzen kannst, hängt von deinem Standort ab." : "DualMate is an independent student project. Services vary by campus."}</p>
        </header>
        <table className="campuses">
          <thead><tr><th scope="col">App</th><th scope="col">{isGerman ? "Passt, wenn du …" : "Choose it if you want …"}</th></tr></thead>
          <tbody>
            <tr><th scope="row">DualMate</th><td>{isGerman ? "Rapla und Mensa als kostenlose Android-Widgets sehen möchtest. Für deine Noten brauchst du den Dualis-Login." : "Free Android widgets for Rapla and canteen menus. Grades require a Dualis login."}</td></tr>
            <tr><th scope="row"><a href="https://apps.apple.com/de/app/dhbw-planner/id6791134218">DHBW Planner</a></th><td>{isGerman ? "deinen Stundenplan auf dem iPhone nutzen möchtest." : "An iPhone timetable."}</td></tr>
            <tr><th scope="row"><a href="https://dhbw.app/">DHBW.app</a></th><td>{isGerman ? "die Angebote deines Standorts direkt im Browser aufrufen möchtest." : "Campus services in a browser without installing an app."}</td></tr>
            <tr><th scope="row"><a href="https://faq.studo.com/de/articles/3758574-hochschul-login">Studo</a></th><td>{isGerman ? "deine Hochschul-Mails über eine App mit Hochschul-Login lesen möchtest." : "University email in an app with university sign-in."}</td></tr>
          </tbody>
        </table>
      </section>

      <div className="final-cta-wrap shell">
        <section className="final-cta">
          <div className="final-cta-inner">
            <div><h2>{text.ctaTitle}</h2><p>{text.ctaText}</p></div>
            <a className="play-store-button" href={`${PLAY_STORE_URL}&referrer=utm_source%3Dwebsite`} aria-label={text.getApp}><img src="/app/google-play.svg" alt="" /></a>
          </div>
        </section>
      </div>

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
