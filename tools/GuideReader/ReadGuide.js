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
    // Record existing socket images only. The companion matches these paths
    // to the thumbnails delivered while rendering the public guide.
    const icons = [];
    function recordIcon(slug, img) {
        const url = img?.currentSrc || img?.src;
        if (icons.length < 64 && /^[a-z0-9-]{1,96}$/.test(slug) && url?.length < 360 &&
            url.startsWith("https://cdn.mobalytics.gg/")) icons.push({ slug, url });
    }
    const skills = Array.from(panel.querySelectorAll("[data-socket-skill-slug]"), row => {
        const lines = row.innerText.split(/\n+/).map(line => line.trim()).filter(Boolean);
        const level = lines.find(line => /^Level \d+$/.test(line));
        const slug = row.dataset.socketSkillSlug;
        const skillIcon = Array.from(row.querySelectorAll("img"))
            .find(img => !img.closest("[data-socket-gem-slug]") && img.src.includes("/SkillIcons/"));
        recordIcon(slug, skillIcon);
        return {
            slug,
            name: lines.find(line => !/^\d+$/.test(line)),
            level: level ? Number(level.slice(6)) : undefined,
            supports: Array.from(row.querySelectorAll("[data-socket-gem-slug]"),
                gem => {
                    const support = gem.dataset.socketGemSlug;
                    recordIcon(support, gem.matches("img") ? gem : gem.querySelector("img"));
                    return support;
                })
        };
    });
    if (!skills.length || skills.some(skill => !skill.name)) return null;

    const name = tab?.innerText.trim() || "Guide";
    const tree = headings.find(node => node.innerText.trim() === "Passive Tree");
    let mainPoints, alternatePriorities, manifoldFirst;
    const passiveSteps = [], ascendancySteps = [];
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
            for (const button of section.querySelectorAll("button")) {
                if (button.innerText.trim() === "Expand Priority" && !button.disabled) button.click();
            }
            const notes = section.innerText;
            // The page can show both numbered lists or just one of them.
            let steps = passiveSteps;
            for (const entry of section.querySelectorAll("[data-priority-slug]")) {
                const slug = entry.dataset.prioritySlug.match(/^node-(\d+)$/);
                const rank = Number(entry.innerText.trim());
                if (steps === passiveSteps && passiveSteps.length && rank === 1) steps = ascendancySteps;
                if (!slug || rank !== steps.length + 1 || steps.length >= 256) break;
                steps.push(Number(slug[1]));
            }
            if (!ascendancySteps.length && /Ascendancy Priority/i.test(notes) && !/Notable Priority/i.test(notes)) {
                ascendancySteps.push(...passiveSteps.splice(0));
            }
            if ((!passiveSteps.length || !ascendancySteps.length && /Ascendancy Priority/i.test(notes))
                && Date.now() - Number(tree.dataset.readerStart) < (index ? 1200 : 6800)) {
                return null;
            }
            // This written direction differs from the numbered Notable Priority list.
            if (/first goal is to reach\s+Overwhelm\s*,\s*after that go for\s+Devastation\s*,\s*Finality/i.test(notes)) {
                alternatePriorities = [25513, 48006, 51867];
            }
            // Keep the author's written campaign recommendation separate
            // from both the numbered list and allocations in the planner ZIP.
            if (/first ascendancy pick (?:will be|is)\s+Manifold Master/i.test(notes)
                && /\b(?:Pit Fighter|Blood of the Arena)\b/i.test(notes)
                && /Traditions of Combat\s+with\s+Karui\b/i.test(notes)) manifoldFirst = true;
        }
    }

    return {
        title: document.querySelector("h1")?.innerText.trim().replace(/^PoE 2\s*/, ""),
        author: document.querySelector('a[href*="/poe-2/profile/"]')?.innerText.trim(),
        updated: document.body.innerText.match(/Updated on\s+([^\n]+)/)?.[1],
        count: Math.max(tabs.length, 1),
        icons,
        variant: {
            name, skills, mainPoints, passiveSteps, alternatePriorities,
            ascendancySteps: ascendancySteps.length ? ascendancySteps : undefined,
            manifoldFirst
        }
    };
})
