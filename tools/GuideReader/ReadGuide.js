// Read the public Skill Gems panel in this dedicated view only.
// The tab list and rows can mount separately as the page renders.
(index => {
    const heading = Array.from(document.querySelectorAll("h2"))
        .find(node => node.innerText.trim() === "Skill Gems");
    if (!heading) return null;
    let panel = heading.parentElement;
    while (panel && !panel.querySelector("[data-socket-skill-slug]")) {
        panel = panel.parentElement;
    }
    if (!panel) return null;

    const tabs = Array.from(panel.querySelectorAll('[role="tab"]'));
    const tab = tabs[index];
    if (tabs.length && !tab) return null;
    if (tab && tab.getAttribute("aria-selected") !== "true") {
        if (!tab.disabled) tab.click();
        return null;
    }
    const skills = Array.from(panel.querySelectorAll("[data-socket-skill-slug]"), row => {
        const lines = row.innerText.split(/\n+/).map(line => line.trim()).filter(Boolean);
        const level = lines.find(line => /^Level \d+$/.test(line));
        return {
            name: lines.find(line => !/^\d+$/.test(line)),
            level: level ? Number(level.slice(6)) : undefined,
            supports: Array.from(row.querySelectorAll("[data-socket-gem-slug]"),
                gem => gem.getAttribute("data-socket-gem-slug"))
        };
    });
    if (!skills.length || skills.some(skill => !skill.name)) return null;
    return {
        title: document.querySelector("h1")?.innerText.trim().replace(/^PoE 2\s*/, ""),
        author: document.querySelector('a[href*="/poe-2/profile/"]')?.innerText.trim(),
        updated: document.body.innerText.match(/Updated on\s+([^\n]+)/)?.[1],
        count: Math.max(tabs.length, 1),
        variant: { name: tab?.innerText.trim() || "Guide", skills }
    };
})
