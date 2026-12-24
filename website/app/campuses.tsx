const campuses = [
  ["Karlsruhe", "Mensa Erzbergerstrasse"],
  ["CAS / Heilbronn", "Mensa am Bildungscampus"],
  ["Mannheim", "Mensaria Metropol, Mensaria Wohlgelegen, Speisenausgabe DHBW Eppelheim"],
  ["Mosbach", "Mensa by Tannenhof"],
  ["Stuttgart", "Mensa Central"],
  ["Ravensburg", "Mensa Ravensburg"],
  ["Villingen-Schwenningen", "Mensa Schwenningen"],
  ["Lörrach", "Mensa Lörrach"],
  ["Horb", "Mensa Horb"],
  ["Heidenheim", "Mensa DHBW Heidenheim"],
  ["Friedrichshafen", "Mensa Fallenbrunnen"],
];

export function Campuses({ german }: { german: boolean }) {
  return (
    <section className="faq-section shell" id="campus">
      <header className="faq-heading">
        <p className="section-kicker">{german ? "Standorte" : "Campuses"}</p>
        <h2>{german ? "Unterstützte Standorte" : "Supported campuses"}</h2>
        <p>{german
          ? "Wähle deine Mensa unabhängig vom Stundenplan. In Karlsruhe kannst du deinen Kurs über Rapla 2.1 einrichten. An anderen Standorten hängt der Import davon ab, welche Kalenderquelle dein Kurs anbietet."
          : "Choose your canteen independently of your timetable. In Karlsruhe, you can set up your course with Rapla 2.1. Elsewhere, timetable support depends on the calendar your course provides."}</p>
      </header>
      <table className="campuses">
        <thead><tr><th scope="col">DHBW</th><th scope="col">{german ? "Mensaplan" : "Canteen menu"}</th></tr></thead>
        <tbody>{campuses.map(([city, menu]) => (
          <tr key={city}><th scope="row">{city}</th><td>{menu}</td></tr>
        ))}</tbody>
      </table>
    </section>
  );
}
