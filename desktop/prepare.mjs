import { cp, mkdir, readFile, writeFile } from "node:fs/promises";

// The instance picker runs before sign-in, when Operately's effective language is English.
const catalog = JSON.parse(await readFile("../app/assets/js/generated/locales/en.json", "utf8"));
async function render(file, format = (text) => text) {
  const template = await readFile(file, "utf8");
  return template.replace(/<%= gettext\("([^"]+)"\) %>/g, (_, key) => {
    if (!Object.hasOwn(catalog, key)) throw new Error(`Missing launcher translation: ${key}`);
    return format(catalog[key]);
  });
}

const html = await render("launcher/index.html.eex", (text) =>
  text.replaceAll("&", "&amp;").replaceAll('"', "&quot;").replaceAll("<", "&lt;"),
);

await mkdir("dist", { recursive: true });
await Promise.all([
  writeFile("dist/index.html", html),
  writeFile("dist/copy-link.txt", await render("launcher/copy-link.txt.eex")),
  writeFile("dist/switch-server.txt", await render("launcher/switch-server.txt.eex")),
  cp("launcher/launcher.js", "dist/launcher.js"),
  cp("launcher/launcher.css", "dist/launcher.css"),
  cp("../app/assets/static/favicon.svg", "dist/logo.svg"),
]);
