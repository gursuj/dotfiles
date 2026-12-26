// Upload custom Paseo project icons. Daemon must be running.
// Run: ELECTRON_RUN_AS_NODE=1 /opt/Paseo/Paseo ~/.paseo/set-project-icons.mjs
//
// Reads ~/.paseo/project-icons/ (local, untracked: public repo, third-party logos):
//   *.png       square icons
//   icons.json  { "/abs/project/root": "file.png" }
import { readFileSync } from "node:fs";
import { homedir } from "node:os";

const paseo = `${homedir()}/.paseo`;
const dir = `${paseo}/project-icons`;
const json = (path) => JSON.parse(readFileSync(path, "utf8"));

// Client lib bundled inside the desktop app. Electron-as-node can import from asar.
const { DaemonClient } = await import(
  "/opt/Paseo/resources/app.asar/node_modules/@getpaseo/client/dist/daemon-client.js"
);

const icons = json(`${dir}/icons.json`);
// Project IDs differ per install -> match on root path.
const projects = json(`${paseo}/projects/projects.json`).filter((p) => !p.archivedAt);

const client = new DaemonClient({
  url: "ws://127.0.0.1:6767/ws",
  clientId: "set-project-icons",
  clientType: "cli",
});
await client.connect();
for (const [root, file] of Object.entries(icons)) {
  const project = projects.find((p) => p.rootPath === root);
  if (!project) {
    console.log("skip (no project)", root);
    continue;
  }
  try {
    const data = readFileSync(`${dir}/${file}`).toString("base64");
    await client.setProjectIcon(project.projectId, { type: "upload", data });
    console.log("ok", file, root);
  } catch (e) {
    console.log("FAIL", file, root, e.message);
    process.exitCode = 1;
  }
}
await client.close();
