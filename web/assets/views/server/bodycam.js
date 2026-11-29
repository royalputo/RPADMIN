import { can } from "../../permissions.js";
import { badge, dataTable, esc, initTables } from "../../components/ui.js";

export async function tab(ctx) {
  const allow = can(ctx.role, "bodycam");
  const players = ctx.snapshot.players || [];
  const camStatus = String((ctx.snapshot.diag || {}).bodycamStatus || "");

  // The connector reports why frames are not arriving. "minimized" means the
  // watched player has their game minimized — MTA cannot capture that and the
  // cam resumes on its own once they bring the game back.
  const camBanner = camStatus && camStatus !== "ok"
    ? `<div class="banner ${camStatus === "minimized" ? "warn" : "danger"}" style="margin-top:16px"><div>
        ${
          camStatus === "minimized"
            ? "<strong>The watched player\u2019s game window is minimized.</strong> MTA cannot capture a minimized game — frames resume automatically once they bring the game back up. Keep the cam running or check again later."
            : `<strong>Body cam status: ${esc(camStatus)}</strong> — frames are not arriving. The player may have screenshots disabled or left the game.`
        }
      </div></div>`
    : "";

  const table = dataTable({
    id: "bodycamPlayers",
    columns: [
      { label: "Player", sortable: true, render: (p) => `<strong>${esc(p.name)}</strong>`, sortValue: (p) => p.name },
      { label: "Account", mono: true, render: (p) => esc(p.account), sortable: true, sortValue: (p) => p.account },
      { label: "Ping", type: "num", sortable: true, render: (p) => `${esc(p.ping)} ms` },
      { label: "Team", render: (p) => esc(p.team) },
      { label: "Status", render: (p) => (p.admin ? badge("staff", "admin") : "") },
      {
        label: "",
        align: "right",
        render: (p) =>
          `<button class="btn sm primary" data-watch="${esc(p.serial)}" data-name="${esc(p.name)}" ${allow ? "" : "disabled"}>Watch</button>`,
      },
    ],
    rows: players,
    empty: "No players online",
  });

  return {
    title: "Body Cam",
    html: `<div class="page-head">
        <div><h2>Body Cam</h2><p>Live low-FPS screen view of a player (about one frame every 1.5s). Admin and Owner only.</p></div>
      </div>

      ${!allow ? '<div class="banner" style="margin-bottom:16px"><div>Your role cannot use the body cam. Ask an Admin or the Owner.</div></div>' : ""}

      ${camBanner}

      <div class="grid cols-2-1">
        <div class="card">
          <div class="card-head">
            <h3 class="card-title" id="camTitle">No feed</h3>
            <span class="pill" id="camStatus">idle</span>
          </div>
          <div class="row" style="margin-bottom:12px; flex-wrap:wrap; align-items:flex-end">
            <label class="field" style="margin:0"><span>Quality</span>
              <select id="camQuality" ${allow ? "" : "disabled"}>
                <option value="256x144:30">144p — fastest fps</option>
                <option value="480x270:55">360p</option>
                <option value="640x360:65">480p</option>
                <option value="1280x720:85" selected>720p — full quality</option>
              </select>
            </label>
            <label class="field" style="margin:0"><span>FPS</span>
              <select id="camFps" ${allow ? "" : "disabled"}>
                <option value="5">5 fps</option>
                <option value="10" selected>10 fps</option>
              </select>
            </label>
            <span class="role-note" style="max-width:240px">Higher quality/fps uses more bandwidth and lowers the real fps — that is limited by the watched player\u2019s connection.</span>
          </div>
          <div class="bodycam-stage" id="camStage">
            <div class="bodycam-placeholder" id="camPlaceholder">Select a player and press Watch.</div>
            <img class="bodycam-frame hidden" id="camFrame" alt="Player screen" />
          </div>
          <div class="row" style="margin-top:12px">
            <button class="btn danger" id="camStop" disabled>Stop</button>
            <span class="muted" id="camMeta" style="font-size:12px"></span>
          </div>
        </div>

        <div class="card">
          <div class="card-head">
            <h3 class="card-title">Players</h3>
            <input class="search" data-filter="bodycamPlayers" placeholder="Search..." />
          </div>
          ${table}
        </div>
      </div>`,
    onMount(el) {
      initTables(el);

      const frame = el.querySelector("#camFrame");
      const placeholder = el.querySelector("#camPlaceholder");
      const status = el.querySelector("#camStatus");
      const title = el.querySelector("#camTitle");
      const stopBtn = el.querySelector("#camStop");
      const meta = el.querySelector("#camMeta");

      let timer = null;
      let playTimer = null;
      let serial = null;
      let playerName = null;
      let queue = [];
      let lastFrameId = 0;
      let waitTicks = 0;
      let frameTimes = [];

      const stopPolling = () => {
        if (timer) {
          clearInterval(timer);
          timer = null;
        }
        if (playTimer) {
          clearInterval(playTimer);
          playTimer = null;
        }
      };

      const resetView = () => {
        stopPolling();
        serial = null;
        playerName = null;
        queue = [];
        lastFrameId = 0;
        waitTicks = 0;
        frameTimes = [];
        frame.classList.add("hidden");
        frame.removeAttribute("src");
        placeholder.classList.remove("hidden");
        placeholder.textContent = "Select a player and press Watch.";
        status.textContent = "idle";
        title.textContent = "No feed";
        stopBtn.disabled = true;
        meta.textContent = "";
      };

      // Playback: drain the buffer at ~4 fps so captured frames play as a
      // continuous low-fps video instead of a once-per-second jump.
      const playNext = () => {
        if (!serial) return;
        const next = queue.shift();
        if (!next) return;
        const now = Date.now();
        frameTimes = frameTimes.filter((t) => now - t <= 5000);
        const fps = (frameTimes.length / 5).toFixed(1);
        frame.src = `data:image/jpeg;base64,${next.frame}`;
        frame.classList.remove("hidden");
        placeholder.classList.add("hidden");
        status.textContent = "live";
        meta.textContent = `${playerName} \u00b7 buffer ${queue.length} \u00b7 ${fps} fps`;
      };

      const poll = async () => {
        if (!serial) return;
        try {
          const rows = await ctx.data.getFrames(ctx.shortId, serial, lastFrameId || 0);
          if (rows.length) {
            const now = Date.now();
            rows.forEach((r) => {
              if (r.id > lastFrameId) {
                lastFrameId = r.id;
                queue.push(r);
                frameTimes.push(now);
              }
            });
            while (queue.length > 24) queue.shift();
            waitTicks = 0;
          } else {
            waitTicks += 1;
            status.textContent = "waiting";
            meta.textContent = `${playerName} \u00b7 waiting for frames`;
            if (waitTicks >= 5) {
              // No frame for ~5s: tell the user why that usually happens.
              placeholder.textContent =
                "No frames yet. The player\u2019s game is most likely minimized \u2014 " +
                "MTA cannot capture a minimized window. Frames appear as soon " +
                "as they bring the game back up.";
              placeholder.classList.remove("hidden");
            }
          }
        } catch (err) {
          status.textContent = "error";
          meta.textContent = err && err.message ? err.message : "Frame request failed";
        }
      };

      const start = async (button) => {
        const nextSerial = button.dataset.watch;
        const nextName = button.dataset.name;
        stopPolling();

        const qv = (el.querySelector("#camQuality").value || "256x144:25").split(":");
        const fps = Number(el.querySelector("#camFps").value) || 5;

        const result = await ctx.data.action(ctx.shortId, "bodycam_start", {
          player: nextName,
          serial: nextSerial,
          width: qv[0],
          height: qv[1],
          quality: qv[2],
          fps,
        });
        if (!result || !result.ok) {
          placeholder.textContent = (result && result.error) || "Could not start the body cam.";
          return;
        }

        serial = nextSerial;
        playerName = nextName;
        queue = [];
        lastFrameId = 0;
        waitTicks = 0;
        frameTimes = [];
        // Show the settings the agent actually applied — if it runs an older
        // connector that ignores them, the badge stays empty.
        const applied = result.settings || null;
        title.innerHTML = `${esc(nextName)}${applied ? ` <span class="badge admin">${esc(String(applied.width))}\u00d7${esc(String(applied.height))} q${esc(String(applied.quality))} @ ${esc(String(applied.fps))}fps</span>` : ""}`;
        stopBtn.disabled = false;
        status.textContent = "starting";
        placeholder.textContent = "Starting camera...";
        placeholder.classList.remove("hidden");

        poll();
        timer = setInterval(poll, 700);
        playTimer = setInterval(playNext, 250);
      };

      const stop = async (sendCommand) => {
        const hadSerial = !!serial;
        resetView();
        if (sendCommand && hadSerial) {
          try {
            await ctx.data.action(ctx.shortId, "bodycam_stop", {});
          } catch {
            /* ignore */
          }
        }
      };

      el.addEventListener("click", (ev) => {
        const button = ev.target.closest("[data-watch]");
        if (button && !button.disabled) start(button);
      });

      stopBtn.addEventListener("click", () => stop(true));

      // Changing quality/fps mid-cam restarts the camera with the new settings.
      ["camQuality", "camFps"].forEach((id) => {
        const sel = el.querySelector("#" + id);
        if (sel) {
          sel.addEventListener("change", () => {
            if (!serial) return;
            const wasName = playerName;
            const wasSerial = serial;
            stop(true).then(() => start({ dataset: { watch: wasSerial, name: wasName } }));
          });
        }
      });

      ctx.onCleanup(() => {
        const hadSerial = !!serial;
        stopPolling();
        if (hadSerial) {
          try {
            ctx.data.action(ctx.shortId, "bodycam_stop", {});
          } catch {
            /* ignore */
          }
        }
      });
    },
  };
}
