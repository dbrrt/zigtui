// The search of the catalog, and a button to copy each piece of code. The
// site works without it.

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

for (const pre of document.querySelectorAll("pre")) {
  const box = document.createElement("div");
  box.className = "code";
  pre.replaceWith(box);
  box.append(pre);
  if (!navigator.clipboard) continue;
  const button = document.createElement("button");
  button.type = "button";
  button.textContent = "Copy";
  button.addEventListener("click", async () => {
    try {
      await navigator.clipboard.writeText(pre.textContent);
      button.textContent = "Copied";
    } catch {
      button.textContent = "Failed";
    }
    setTimeout(() => (button.textContent = "Copy"), 1500);
  });
  box.append(button);
}

// Shows the current widget in the list, without scrolling the page as
// `scrollIntoView` does.
const current = document.querySelector(".side [aria-current]");
if (current) {
  const side = current.closest(".side");
  side.scrollTop += current.getBoundingClientRect().top - side.getBoundingClientRect().top - side.clientHeight / 2;
}
