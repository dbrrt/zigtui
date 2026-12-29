// The search of the catalog. The site works without it.

const search = document.getElementById("search");
if (search) {
  const groups = [...document.querySelectorAll(".group")].map((element) => {
    const title = element.querySelector("h2").textContent;
    const cards = [...element.querySelectorAll(".card")].map((card) => ({
      element: card,
      text: (card.textContent + " " + title).toLowerCase(),
    }));
    return { element, cards };
  });

  const filter = () => {
    const words = search.value.toLowerCase().split(/\s+/).filter(Boolean);
    let total = 0;
    for (const group of groups) {
      let shown = 0;
      for (const card of group.cards) {
        const matches = words.every((word) => card.text.includes(word));
        card.element.hidden = !matches;
        if (matches) shown += 1;
      }
      group.element.hidden = shown === 0;
      total += shown;
    }
    document.getElementById("nothing").hidden = total > 0;
  };
  search.addEventListener("input", filter);
  // The browser may fill it in again when going back.
  window.addEventListener("pageshow", filter);

  document.addEventListener("keydown", (event) => {
    if (event.key !== "/" || event.ctrlKey || event.metaKey || event.altKey) return;
    if (document.activeElement === search) return;
    event.preventDefault();
    search.focus();
  });
}
