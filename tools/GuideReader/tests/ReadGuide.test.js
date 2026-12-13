// Run with node --test tools/GuideReader/tests/ReadGuide.test.js.
const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");
const source = fs.readFileSync(require.resolve("../ReadGuide.js"), "utf8");

function read(lists, notes = "") {
    const skill = { innerText: "Cyclone", dataset: { socketSkillSlug: "cyclone" }, querySelectorAll: () => [] };
    const panel = {
        querySelector: () => skill,
        querySelectorAll: selector => selector === "[data-socket-skill-slug]" ? [skill] : []
    };
    const entries = lists.flatMap(ids => ids.map((id, i) => ({
        dataset: { prioritySlug: "node-" + id }, innerText: String(i + 1)
    })));
    const section = {
        innerText: "Main: 50 123 Set 1: 20 20 Set 2: 20 20\n" + notes,
        querySelector: () => null,
        querySelectorAll: selector => selector === "[data-priority-slug]" ? entries : []
    };
    const headings = [
        { innerText: "Skill Gems", parentElement: panel },
        { innerText: "Passive Tree", parentElement: { innerText: "Main:", parentElement: section },
            dataset: { readerIndex: "0", readerStart: "0" } }
    ];
    const document = { body: { innerText: "" }, querySelectorAll: () => headings, querySelector: () => null };
    const result = vm.runInNewContext(source, { document })(0);
    return JSON.parse(JSON.stringify(result.variant));
}

test("keeps the numbered main and ascendancy priorities separate from written advice", () => {
    const steps = [57008, 34566, 30726, 49122, 50042];
    const variant = read([[59915, 25513], steps], "Notable Priority\nAscendancy Priority");
    assert.equal(variant.mainPoints, 73);
    assert.deepEqual(variant.passiveSteps, [59915, 25513]);
    assert.deepEqual(variant.ascendancySteps, steps);
    assert.equal(variant.manifoldFirst, undefined);
});

test("recognizes the campaign note only when its three recommendations are present", () => {
    const note = "First Ascendancy pick will be\nManifold Master\nBlood of the Arena\nTraditions of Combat with Karui";
    assert.equal(read([[25513], [46444]], note).manifoldFirst, true);
    assert.equal(read([[25513], [46444]], note.replace("Karui", "other")).manifoldFirst, undefined);
});

test("handles single priority groups without inventing steps for missing lists", () => {
    assert.deepEqual(read([[46444]], "Ascendancy Priority").ascendancySteps, [46444]);
    assert.deepEqual(read([[46444]], "Ascendancy Priority").passiveSteps, []);
    assert.equal(read([[25513]], "Notable Priority").ascendancySteps, undefined);
    assert.equal(read([]).ascendancySteps, undefined);
});
