// Task changes: everything a factory task changed, across all its worktrees (tasks/<task>/<folder>), each branch
// against its base, committed and uncommitted. props: { task, root } (root = the factory folder).
// scripts/task-changes.sh (run by launch-lead.sh) copies this folder into the Herdr app's mods/ and splits it beside the lead.
// Data comes from scripts/task-diff.sh; the diff view is adapted from Herdr's own Changes panel.
import { View, div } from "gpui-kit";
import { v_flex, h_flex, Scrollbar, v_virtual_list } from "gpui-base";
import { exec, readTextFile, watchFolder, theme, settings, props } from "herdr";

const READ = ["--no-optional-locks", "-c", "core.fsmonitor=false", "-c", "diff.autoRefreshIndex=false"];
const countLines = (text) => text ? text.split("\n").length - Number(text.endsWith("\n")) : 0;
const untab = (text) => text.replace(/[^\t]*\t/g, (s) => s.slice(0, -1).padEnd((s.length - 1) - (s.length - 1) % 4 + 4));
const folder = (dir) => dir.split("/").pop();
const sum = (files, k) => files.reduce((n, f) => n + f[k], 0);

function diffRows(lines) {
  let old = 0, next = 0;
  return lines.map((line) => {
    const match = /^@@ -(\d+)(?:,\d+)? \+(\d+)/.exec(line);
    if (match) { old = +match[1]; next = +match[2]; return { kind: "@", text: line }; }
    const kind = line[0];
    if (kind === "-") return { kind, number: old++, text: untab(line.slice(1)) || " " };
    if (kind === "+") return { kind, number: next++, text: untab(line.slice(1)) || " " };
    if (kind === " ") { old++; return { kind, number: next++, text: untab(line.slice(1)) || " " }; }
    return { kind: "", text: line };
  });
}

export default class TaskChanges extends View {
  init(_props, cx) {
    const p = props() ?? {};
    this.task = p.task; this.root = p.root; this.repos = []; this.rows = []; this.diffWidth = 0; this.open = null;
    if (!this.task || !this.root) { this.error = "Open with props { task, root }"; return; }
    this.refresh(cx);
    cx.spawn(async () => {
      try { for (;;) { await watchFolder(`${this.root}/tasks/${this.task}`); this.dirty = true; } }
      catch { this.poll = true; }
    });
    // ponytail: file events only set a flag; at most one refresh per 3 s, so installs and builds don't storm git.
    cx.timer.every(3000, (cx) => { if (this.dirty || this.poll) this.refresh(cx); });
  }

  refresh(cx) {
    if (this.loading) return;
    this.loading = true; this.dirty = false;
    cx.spawn(async (cx) => {
      try {
        const r = await exec("bash", [`${this.root}/scripts/task-diff.sh`, this.task], { cwd: this.root, timeout: 60000 });
        if (r.code !== 0) throw new Error(r.stderr.trim() || `task-diff.sh exited ${r.code}`);
        this.repos = JSON.parse(r.stdout); this.error = null;
        if (this.open && !this.find(this.open).file) { this.open = null; this.setLines([]); }
        // The first changed file's diff shows until you pick another.
        const first = this.repos.find((x) => x.files.length);
        if (!this.open && !this.closed && first) this.open = { dir: first.dir, path: first.files[0].path };
        if (this.open) await this.load(this.open).catch(() => this.setLines(["Cannot preview this diff (too large or unreadable)"]));
      } catch (e) { this.error = String(e?.message ?? e); }
      finally { this.loading = false; cx.notify(); }
    });
  }

  find(o) {
    const repo = this.repos.find((r) => r.dir === o.dir);
    return { repo, file: repo?.files.find((f) => f.path === o.path) };
  }

  async load(o) {
    const { repo, file } = this.find(o);
    if (!file) return;
    let lines;
    if (file.untracked) {
      const text = await readTextFile(`${repo.dir}/${file.path}`).catch(() => null);
      if (text === null) lines = ["Cannot preview this file (binary, too large, or unreadable)"];
      else if (text.includes("\0")) lines = ["Binary file · no text diff"];
      else {
        file.add = countLines(text);
        lines = [`@@ -0,0 +1,${file.add} @@`, ...text.slice(0, 400000).replace(/\n$/, "").split("\n").slice(0, 1500).map((l) => `+${l}`)];
      }
    } else {
      const r = await exec("git", [...READ, "diff", repo.mb, "--no-ext-diff", "--no-textconv", "--no-color", "--", file.path], { cwd: repo.dir });
      if (r.code !== 0) throw new Error(r.stderr);
      const all = r.stdout.replace(/\n$/, "").split("\n"), at = all.findIndex((l) => l.startsWith("@@"));
      lines = at < 0 ? ["Binary file or no text diff"] : all.slice(at);
    }
    if (this.open === o) this.setLines(lines.slice(0, 1500).map((l) => l.length > 4000 ? l.slice(0, 4000) + "… (line truncated)" : l));
  }

  setLines(lines) {
    this.rows = diffRows(lines);
    this.diffWidth = Math.max(300, ...this.rows.map((row) => (row.text.length + 1) * 7 + 50));
  }

  pick(o, cx) {
    const same = this.open?.dir === o.dir && this.open?.path === o.path;
    this.open = same ? null : o; this.closed = same; this.note = null; this.setLines([]);
    if (this.open) cx.spawn(async (cx) => {
      try { await this.load(o); } catch (e) { if (this.open === o) this.note = `Cannot preview this diff: ${e}`; }
      cx.notify();
    });
    cx.notify();
  }

  diffRow({ kind, number, text }, t) {
    if (kind === "@") return div().w_full().px(12).h(20).flex_none().truncate().bg(t.raised).text_color(t.dim).child(text);
    return h_flex().w_full().h(20).flex_none().gap(10).when(kind === "+", (e) => e.bg(t.ansi2 + "18")).when(kind === "-", (e) => e.bg(t.ansi1 + "18"))
      .child(div().w(30).flex_none().text_right().text_color(t.dim).child(number === undefined ? "" : String(number)))
      .child(div().flex_1().min_w(0).truncate().child(text));
  }

  stats(e, add, del, t) {
    return e.when(add > 0, (e) => e.child(div().text_size(11).text_color(t.ansi2).child(`+${add}`)))
      .when(del > 0, (e) => e.child(div().text_size(11).text_color(t.ansi1).child(`−${del}`)));
  }

  repoRow(r, t) {
    return h_flex().id(`repo-${r.dir}`).h(30).flex_none().px(8).mt(4).gap(8).items_center()
      .child(div().font_semibold().flex_none().child(folder(r.dir)))
      .child(div().flex_1().min_w(0).truncate().text_size(11).text_color(t.dim)
        .child(`${r.branch || "detached"} → ${r.base} · ${r.ahead} commit${r.ahead === 1 ? "" : "s"}${r.files.length ? "" : " · no changes"}`))
      .map((e) => this.stats(e, sum(r.files, "add"), sum(r.files, "del"), t));
  }

  fileRow(r, f, t) {
    const parts = f.path.split("/"), name = parts.pop(), o = { dir: r.dir, path: f.path };
    const open = this.open?.dir === r.dir && this.open?.path === f.path;
    return h_flex().id(`f-${r.dir}/${f.path}`).h(26).flex_none().pl(16).pr(8).gap(8).items_center().rounded(7).cursor_pointer()
      .when(open, (e) => e.bg(t.selected)).hover((s) => s.bg(t.hover)).on_click((_e, cx) => this.pick(o, cx))
      .child(div().w(14).text_size(11).text_color(f.status === "A" ? t.ansi2 : f.status === "D" || f.status === "U" ? t.ansi1 : t.blocked).child(f.status))
      .child(h_flex().flex_1().min_w(0).child(div().text_color(t.dim).truncate().child(parts.length ? parts.join("/") + "/" : "")).child(div().max_w(260).min_w(0).truncate().child(name)))
      .map((e) => this.stats(e, f.add, f.del, t));
  }

  render() {
    const t = theme(), files = this.repos.flatMap((r) => r.files);
    const items = this.repos.flatMap((r) => [this.repoRow(r, t), ...r.files.slice(0, 1000).map((f) => this.fileRow(r, f, t))]);
    const empty = this.error || (this.loading && !this.repos.length ? "Loading changes…" : !this.repos.length ? "No worktrees yet" : null);
    return v_flex().id("task-changes").size_full().min_h(0).overflow_hidden().bg(t.background).text_color(t.foreground).text_size(13)
      .child(h_flex().h(42).flex_none().px(14).gap(8).items_center().border_b(1).border_color(t.border)
        .child(div().font_semibold().child("Task changes"))
        .child(div().px(5).py(1).rounded(4).border_1().border_color(t.border).text_size(10).text_color(t.muted).child(this.task ?? "?"))
        .child(div().text_size(11).text_color(t.dim).child(`${this.repos.length} repos · ${files.length} files`))
        .child(div().flex_1()).map((e) => this.stats(e, sum(files, "add"), sum(files, "del"), t)))
      .child(div().flex_1().min_h(44).max_h(items.length * 30 + 12).relative().border_b(1).border_color(t.border)
        .child(v_flex().id("task-changes-list").absolute().inset_0().overflow_y_scroll().p(6).children(items)
          .when(Boolean(empty), (e) => e.child(div().p(8).text_color(this.error ? t.ansi1 : t.dim).child(empty))))
        .child(Scrollbar.vertical("task-changes-list").absolute().inset_0()))
      .child(div().flex_1().min_h(0).relative().font_family(settings().font_family ?? "JetBrains Mono").text_size(11)
        .child(div().id("task-changes-diff-x").size_full().overflow_x_scrollbar()
          .child(div().w_full().min_w(this.diffWidth).h_full().child(v_virtual_list("task-changes-diff", this.rows.length, 20, (i) => String(i),
            (range) => this.rows.slice(range.start, range.end).map((row) => this.diffRow(row, t))).size_full())))
        .child(Scrollbar.vertical("task-changes-diff").viewport_from_layout().absolute().inset_0())
        .when(!this.open && files.length > 0, (e) => e.child(div().absolute().top(6).px(12).text_color(t.dim).child("Select a file to view its changes"))))
      .when(Boolean(this.note), (e) => e.child(div().px(10).py(6).text_size(11).text_color(t.ansi1).child(this.note)));
  }
}
