// Read only the public guide panels in this dedicated view.
// The tab list and rows can mount separately as the page renders.
(index => {
    // The site generates the Build Planner ZIP locally. Use its normal public
    // export and confirmation controls after all the tabs have been read.
    if (index < 0) {
        const scope = index === -1 ? document : document.querySelector('[role="dialog"]');
        const button = Array.from(scope?.querySelectorAll("button") || [])
            .find(node => node.innerText.trim() === "Download Build File");
        if (!button || button.disabled) return false;
        button.click();
        return true;
    }

    const headings = Array.from(document.querySelectorAll("h2"));
    const heading = headings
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

    const name = tab?.innerText.trim() || "Guide";
    const tree = headings.find(node => node.innerText.trim() === "Passive Tree");
    let mainPoints, alternatePriorities;
    const passiveSteps = [];
    if (tree) {
        // The priorities are mounted lazily when the tree first comes into view.
        if (tree.dataset.readerIndex !== String(index)) {
            tree.dataset.readerIndex = String(index);
            tree.dataset.readerStart = String(Date.now());
            tree.scrollIntoView();
        }
        let section = tree.parentElement;
        while (section && !section.innerText.includes("Main:")) section = section.parentElement;
        section = section?.parentElement;
        const selected = section?.querySelector('[role="tab"][aria-selected="true"]');
        if (section && section !== document.body && (!selected || selected.innerText.trim() === name)) {
            const counts = section.innerText.match(/Main:\s*(\d+)\s+(\d+)\s+Set 1:\s*(\d+)\s+(\d+)\s+Set 2:\s*(\d+)\s+(\d+)/);
            if (counts) {
                const [, left, total, left1, total1, left2, total2] = counts.map(Number);
                mainPoints = total - left - (total1 - left1) - (total2 - left2);
            }
            const expand = Array.from(section.querySelectorAll("button"))
                .find(node => node.innerText.trim() === "Expand Priority");
            if (expand && !expand.disabled) expand.click();
            for (const entry of section.querySelectorAll("[data-priority-slug]")) {
                const slug = entry.dataset.prioritySlug.match(/^node-(\d+)$/);
                // Ascendancy Priority starts a separate list numbered from 1.
                if (!slug || Number(entry.innerText.trim()) !== passiveSteps.length + 1) break;
                passiveSteps.push(Number(slug[1]));
            }
            if (!passiveSteps.length && Date.now() - Number(tree.dataset.readerStart) < (index ? 1200 : 4500)) {
                return null;
            }
            // This written direction differs from the numbered Notable Priority list.
            if (/first goal is to reach\s+Overwhelm\s*,\s*after that go for\s+Devastation\s*,\s*Finality/i.test(section.innerText)) {
                alternatePriorities = [25513, 48006, 51867];
            }
        }
    }

    return {
        title: document.querySelector("h1")?.innerText.trim().replace(/^PoE 2\s*/, ""),
        author: document.querySelector('a[href*="/poe-2/profile/"]')?.innerText.trim(),
        updated: document.body.innerText.match(/Updated on\s+([^\n]+)/)?.[1],
        count: Math.max(tabs.length, 1),
        variant: { name, skills, mainPoints, passiveSteps, alternatePriorities }
    };
})
