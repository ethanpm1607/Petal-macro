"""Tad sync console. Uses the MAIN bot: reads the token and channel from Petal's
settings/nm_config.ini. The token is only used to connect to Discord."""
import asyncio
import builtins
import io
import json
import logging
import re
import sys
from collections import deque
from datetime import datetime, timedelta, timezone
from logging.handlers import RotatingFileHandler
from pathlib import Path

import discord
from prompt_toolkit import PromptSession
from prompt_toolkit.patch_stdout import patch_stdout

# Channel the alts read (same ID as Misc > Field Following)
DESTINATION_CHANNEL_ID = 0
# Text channels starting with this are the alts' status channels
ALT_CHANNEL_PREFIX = "alt"
# Natro command prefix until it is changed (main: Natro, alts: "prefix" command)
PREFIX = "?"
ALT_PREFIX = "!"  # what ALT SETUP.bat gives to every alt
PREFIX_CHARS = r"[!?.,;:+=*$&~^/-]{1,3}"

HERE = Path(__file__).resolve().parent
CONFIG = HERE.parent / "settings" / "nm_config.ini"

FIELDS = [
    "Bamboo", "Blue Flower", "Cactus", "Clover", "Coconut", "Dandelion",
    "Mountain Top", "Mushroom", "Pepper", "Pineapple", "Pine Tree",
    "Pumpkin", "Rose", "Spider", "Strawberry", "Stump", "Sunflower",
]
LOOKUP = {f.replace(" ", "").lower(): f for f in FIELDS}
ALIASES = {"pine": "Pine Tree", "blue": "Blue Flower", "bf": "Blue Flower", "mountain": "Mountain Top"}

HELP = """
  alts                      show which alts are connected and their field
  go <field> [alt|all]      send alts to a field. Natro Alt Mini stays there until
                            "back". Normal Petal only knows "go <field>", 15 min
  back <alt|all>            follow the main again (Natro Alt Mini)
  move <field> <alt|all>    change the fixed field and restart the macro
  vip <alt|all>             close Roblox, join the VIP server and start the macro
                            (you can also type !vip in an alt's channel)
  patterns                  list the patterns you can use
  pattern <name> <field> <alt|all>
                            send a pattern, set it for that field and restart
  start|stop|pause|rejoin|ss <alt|all|main|everything>
  follow boost|all|off      when alts follow the main: only boosts, every
                            field it gathers in, or never
  auto on|off               start each alt by itself when Petal opens
  logs <alt|main|tadsync|all|off>
  prefix <symbol>           command prefix of ALL alts, e.g. prefix !
                            (the main keeps its own)
  fields                    list the fields
  reload                    restart the console (automatic after an update)
  help / exit

  <alt> = alt-1 or just the number (1).  all = every alt.
  everything = main + alts.
  Examples:  start all     go bamboo     go bamboo 2     back 2     move pine 1
             pattern PineSkirt pine all
"""

AUTO_START = True  # Start each alt when its Petal connects
AUTO_START_DELAY = 8  # seconds
STOP_WINDOW = 60  # no auto start if it was stopped less than this many seconds ago

RELOAD_EXIT_CODE = 75  # INICIAR.bat opens the console again on this code
STATE_FILE = HERE / "reload_state.json"
SETTINGS_FILE = HERE / "console_settings.json"  # options kept after closing
FOLLOW_MODES = ("boost", "all", "off")
PATTERN_DIR = HERE / "patterns"  # put your .ahk patterns here
TRUST_TIMEOUT = 300  # seconds to accept a new pattern on the RDP
BUILT_IN = ["Auryn", "CornerXSnake", "Diamonds", "e_lol", "Fork", "Lines", "Slimline",
            "Snake", "Squares", "Stationary", "SuperCat", "XSnake"]
# Optional <pattern>.json (Natro's own format) -> keys in field_config.ini
PRESET_KEYS = {
    "PatternSize": "size", "PatternReps": "width", "PatternShift": "shiftlock",
    "PatternInvertFB": "invertFB", "PatternInvertLR": "invertLR", "UntilMins": "gathertime",
    "UntilPack": "percent", "ReturnType": "convert", "SprinklerLoc": "sprinkler",
    "SprinklerDist": "distance", "RotateDirection": "camera", "RotateTimes": "turns",
    "DriftCheck": "drift",
}
RISKY = r"\b(Run|RunWait|Download|DllCall|ComObject|FileDelete|FileAppend|FileOpen|RegWrite|DirDelete)\b"

# The Alts tab of the new Natro window reads ui/state.json and leaves commands in ui/cmd-*.txt
UI_DIR = HERE / "ui"
UI_STATE = UI_DIR / "state.json"

file_log = logging.getLogger("tadsync")
recent = deque(maxlen=40)  # last lines, for the Alts tab


def print(*args):
    builtins.print(*args)
    recent.extend(t.strip()[:200] for t in " ".join(map(str, args)).splitlines() if t.strip())


def show(source, text):
    # Strip control characters: this text comes from Discord
    text = " | ".join(t.strip() for t in text.splitlines() if t.strip())
    text = "".join(c for c in text if c.isprintable())[:400]
    line = f"{datetime.now():%H:%M:%S} [{source}] {text}"
    print(line)
    file_log.info(line)


def read_config(path):
    global DESTINATION_CHANNEL_ID
    values = {}
    raw = path.read_bytes()
    for line in raw.decode("utf-16" if raw[:2] == b"\xff\xfe" else "utf-8-sig", errors="replace").splitlines():
        key, sep, value = line.partition("=")
        if sep:
            values[key.strip().lower()] = value.strip()
    if values.get("fieldfollowingchannelid", "").isdigit():  # chosen in Petal: Alts, Add an alt
        DESTINATION_CHANNEL_ID = int(values["fieldfollowingchannelid"])
    token, channel = values.get("bottoken", ""), values.get("mainchannelid", "")
    if not token or not channel.isdigit():
        raise ValueError("Bot Token or Main Channel ID is missing in Petal")
    return token, int(channel), values.get("commandprefix") or PREFIX


def load_settings():
    try:
        data = json.loads(SETTINGS_FILE.read_text(encoding="utf-8"))
        return data if isinstance(data, dict) else {}
    except (OSError, ValueError):
        return {}


def save_setting(key, value):
    try:
        SETTINGS_FILE.write_text(json.dumps({**load_settings(), key: value}), encoding="utf-8")
    except OSError as error:
        print(f"  Could not save the option: {error}")


def is_valid_code(path):
    try:
        compile(path.read_text(encoding="utf-8"), str(path), "exec")
        return True
    except (OSError, SyntaxError, ValueError):
        return False


def local_patterns():
    files = PATTERN_DIR.glob("*.ahk") if PATTERN_DIR.is_dir() else []
    return {f.stem: f for f in sorted(files) if re.fullmatch(r"[\w-]+", f.stem)}


def load_preset(name, field):
    """Recommended settings, only if the preset was made for this field."""
    path = PATTERN_DIR / f"{name}.json"
    if not path.is_file():
        return {}
    data = json.loads(path.read_text(encoding="utf-8-sig"))
    if data.get("Name") != field:
        return {}
    values = {ini: str(data[key]) for key, ini in PRESET_KEYS.items() if key in data}
    return {k: v for k, v in values.items() if re.fullmatch(r"[\w. -]+", v)}


def edit_field_config(text, field, changes):
    """Change keys inside [field] and leave the rest of the file untouched."""
    lines, inside, done = text.splitlines(keepends=True), False, set()
    for i, line in enumerate(lines):
        body = line.strip()
        if body.startswith("["):
            inside = body == f"[{field}]"
        elif inside and "=" in body:
            key = body.split("=", 1)[0].strip()
            if key in changes:
                lines[i] = f"{key}={changes[key]}" + line[len(line.rstrip("\r\n")):]
                done.add(key)
    if done != set(changes):
        raise ValueError(f"field_config.ini does not look right for {field}")
    return "".join(lines)


def find_field(text):
    key = text.replace(" ", "").lower()
    if key in LOOKUP or key in ALIASES:
        return LOOKUP.get(key) or ALIASES[key]
    matches = [f for k, f in LOOKUP.items() if key and k.startswith(key)]
    return matches[0] if len(matches) == 1 else None


def get_boosted_field(text):
    """Field in the main's 'Boosted: ...' message. Stump is ignored on purpose."""
    for found in re.findall(r"Boosted:[ \t]*([^\r\n]+)", text):
        field = LOOKUP.get(found.replace(" ", "").lower())
        if field and field != "Stump":
            return field
    return None


def get_gather_field(text):
    """Field in the main's 'Gathering: ...' message, e.g. 'Gathering: Polar Quest - Rose'."""
    for found in re.findall(r"Gathering:[ \t]*([^\r\n]+)", text):
        for part in found.split(" - "):
            field = LOOKUP.get(part.replace(" ", "").lower())
            if field and field != "Stump":
                return field
    return None


def get_text(message):
    parts = [message.content or ""]
    for embed in message.embeds:
        parts += [embed.title or "", embed.description or ""]
        parts += [f"{f.name}: {f.value}" for f in embed.fields]
    if message.attachments:
        parts.append("(image or file on Discord)")
    return "\n".join(p for p in parts if p)


class TadSync(discord.Client):
    def __init__(self, source_id, main_prefix=PREFIX):
        intents = discord.Intents.default()
        intents.message_content = True
        super().__init__(intents=intents)
        self.source_id = source_id
        self.main_prefix = main_prefix
        self.alt_prefixes = self.load_prefixes()  # channel id -> prefix
        self.log_filter = "all"
        self.busy = set()
        self.auto = AUTO_START
        self.follow_mode = self.load_follow_mode()
        self.stopped = {}
        self.starting = set()
        self.session = None
        self.reload_requested = asyncio.Event()
        self.reloaded_at = None
        self.alt_info = {}  # channel id -> field, last status and when

    @staticmethod
    def load_follow_mode():
        mode = load_settings().get("follow")
        return mode if mode in FOLLOW_MODES else "boost"

    @staticmethod
    def load_prefixes():
        saved = load_settings().get("alt_prefixes")
        saved = saved if isinstance(saved, dict) else {}
        return {k: v for k, v in saved.items() if isinstance(v, str) and re.fullmatch(PREFIX_CHARS, v)}

    def prefix(self, channel):
        return self.main_prefix if channel.id == self.source_id else self.alt_prefixes.get(str(channel.id), ALT_PREFIX)

    def main_field(self, text):
        """Where the alts should go after this message from the main, if anywhere."""
        if self.follow_mode == "off":
            return None
        return get_boosted_field(text) or (get_gather_field(text) if self.follow_mode == "all" else None)

    def save_state(self):
        state = {"auto": self.auto, "logs": self.log_filter, "time": datetime.now(timezone.utc).timestamp(),
                 "stopped": {str(k): v for k, v in self.stopped.items()}}
        STATE_FILE.write_text(json.dumps(state), encoding="utf-8")

    def load_state(self):
        """Restore the options after a reload (ignored after a normal start)."""
        try:
            state = json.loads(STATE_FILE.read_text(encoding="utf-8"))
            STATE_FILE.unlink()
            when = datetime.fromtimestamp(state["time"], timezone.utc)
            if datetime.now(timezone.utc) - when > timedelta(minutes=2):
                return
            self.auto, self.log_filter = bool(state["auto"]), str(state["logs"])
            self.stopped = {int(k): float(v) for k, v in state["stopped"].items()}
            self.reloaded_at = when
        except (OSError, ValueError, KeyError, TypeError, AttributeError):
            pass

    async def catch_up(self):
        """Send a boost that the main announced while the console was reloading."""
        when, self.reloaded_at = self.reloaded_at, None
        source, field = self.get_channel(self.source_id), None
        if when is None or source is None:
            return
        try:
            async for message in source.history(limit=50, after=when, oldest_first=True):
                field = self.main_field(get_text(message)) or field
        except discord.DiscordException as error:
            show("error", f"Could not read missed messages: {error}")
        if field:
            await self.follow(field)

    async def watch_code(self):
        """Reload when app.py changes, once nothing is running or being typed."""
        path = Path(__file__).resolve()
        loaded = seen = path.stat().st_mtime_ns
        while True:
            await asyncio.sleep(2)
            try:
                current = path.stat().st_mtime_ns
            except OSError:
                continue
            if current == loaded:
                seen = current
                continue
            if current != seen:  # still being written, look again
                seen = current
                continue
            if not is_valid_code(path):
                show("bot", "The new version has an error, keeping the current one")
                loaded = current
                continue
            if self.busy or self.starting or (self.session and self.session.default_buffer.text):
                continue
            show("bot", "Update found, reloading")
            self.reload_requested.set()
            return

    def destination(self):
        return self.get_channel(DESTINATION_CHANNEL_ID)

    def alts(self):
        source = self.get_channel(self.source_id)
        if source is None:
            return []
        skip = (self.source_id, DESTINATION_CHANNEL_ID)
        found = [c for c in source.guild.text_channels
                 if c.name.lower().startswith(ALT_CHANNEL_PREFIX) and c.id not in skip]
        return sorted(found, key=lambda c: c.name)

    def pick(self, name):
        """'1', 'alt-1' or 'all' -> list of channels."""
        name, alts = name.lower().lstrip("#"), self.alts()
        if name == "all":
            return alts
        if name.isdigit():
            return [c for c in alts if re.findall(r"\d+", c.name)[:1] == [name]]
        return [c for c in alts if c.name.lower() == name]

    async def send(self, channel, text):
        try:
            await channel.send(text)
            return True
        except discord.DiscordException as error:
            show("error", f"Could not write in #{channel.name}: {error}")
            return False

    async def send_file(self, channel, folder, filename, data):
        """Have Petal save a file with its download command."""
        def check(m):
            return m.channel.id == channel.id and m.embeds and re.search(r"Downloaded `|Error|can use commands|No attachment", get_text(m))
        waiter = asyncio.ensure_future(self.wait_for("message", check=check, timeout=30))
        await asyncio.sleep(0)
        try:
            await channel.send(f"{self.prefix(channel)}download {folder}", file=discord.File(io.BytesIO(data), filename))
            reply = get_text(await waiter)
        except (discord.DiscordException, asyncio.TimeoutError) as error:
            waiter.cancel()
            reply = f"no reply ({type(error).__name__})"
        if "Downloaded `" not in reply:
            show(channel.name, f"Could not send {filename}: {reply}")
            return False
        return True

    async def get_field_config(self, channel):
        def check(m):
            return m.channel.id == channel.id and any(a.filename == "field_config.ini" for a in m.attachments)
        waiter = asyncio.ensure_future(self.wait_for("message", check=check, timeout=30))
        await asyncio.sleep(0)
        try:
            await channel.send(self.prefix(channel) + "upload settings\\field_config.ini")
            message = await waiter
            file = next(a for a in message.attachments if a.filename == "field_config.ini")
            return (await file.read()).decode("utf-8-sig")
        except (discord.DiscordException, asyncio.TimeoutError, UnicodeDecodeError):
            waiter.cancel()
            return None

    async def set_pattern(self, channel, name, field, data, changes):
        if channel.id in self.busy:
            show(channel.name, "Already busy, please wait")
            return
        self.busy.add(channel.id)
        try:
            config = await self.get_field_config(channel)
            if config is None:
                show(channel.name, "Pattern not set: could not read field_config.ini (is Petal open?)")
                return
            config = edit_field_config(config, field, changes)
            if data and not await self.send_file(channel, "patterns", f"{name}.ahk", data):
                return
            if not await self.send_file(channel, "settings", "field_config.ini", config.encode("utf-8")):
                return
            if data:
                show(channel.name, f"Restarting Petal. If its RDP asks about {name}, click OK and then Yes")
            if await self.ask(channel, f"{self.prefix(channel)}stop", r"Connected to Discord", TRUST_TIMEOUT if data else 60) is None:
                show(channel.name, f"Petal did not come back. Check its RDP, then use: start {channel.name}")
                return
            await asyncio.sleep(5)
            # Setting the field again makes Natro load the new defaults into the Gather tab
            reply = await self.ask(channel, f"{self.prefix(channel)}get FieldName1", r"FieldName1:", 15) or ""
            if reply.split("FieldName1:")[-1].strip() == field:
                await self.ask(channel, f"{self.prefix(channel)}set FieldName1 {field}", r"Set `", 15)
                reply = await self.ask(channel, f"{self.prefix(channel)}get FieldPattern1", r"FieldPattern1:", 15) or ""
                if reply.split("FieldPattern1:")[-1].strip().lower() != name.lower():
                    show(channel.name, f"Petal did not load {name}. Was it accepted on its RDP?")
            reply = await self.ask(channel, f"{self.prefix(channel)}start", r"Starting Macro|already been started|not found", 15)
            started = reply and "not found" not in reply
            show(channel.name, f"DONE, {field} uses {name}" + ("" if started else f". It did not start, use: start {channel.name}"))
        except ValueError as error:
            show(channel.name, f"Pattern not set: {error}")
        finally:
            self.busy.discard(channel.id)

    async def pattern_command(self, args):
        files = local_patterns()
        names = {n.lower(): n for n in [*BUILT_IN, *files]}
        name = names.get(args[0].lower()) if args else None
        field = find_field("".join(args[1:-1])) if len(args) > 2 else None
        targets = self.pick(args[-1]) if len(args) > 2 else []
        if not (name and field and targets):
            print("  Usage: pattern <name> <field> <alt|all>   Example: pattern PineSkirt pine 1")
            print("  Names: type patterns")
            return
        data = files[name].read_bytes() if name in files else None
        if data is not None:
            text = data.decode("utf-8", errors="replace")
            if len(data) > 200_000 or re.search(r"^\s*patterns\[", text, re.I | re.M):
                print(f"  {name} is too big or made for an old Natro version")
                return
            risky = sorted(set(re.findall(RISKY, text, re.I)))
            if risky:
                print(f"  WARNING: {name} uses {', '.join(risky)}. Only accept it in Petal if you trust the author")
        try:
            preset = load_preset(name, field)
        except ValueError:
            print(f"  {name}.json is not valid, using only the pattern")
            preset = {}
        changes = {**preset, "pattern": name}
        await asyncio.gather(*(self.set_pattern(c, name, field, data, changes) for c in targets))

    async def ask(self, channel, text, pattern, timeout):
        """Send a command and wait for Petal's reply (an embed)."""
        def check(m):
            return m.channel.id == channel.id and m.embeds and re.search(pattern, get_text(m), re.I)
        waiter = asyncio.ensure_future(self.wait_for("message", check=check, timeout=timeout))
        await asyncio.sleep(0)
        if text and not await self.send(channel, text):
            waiter.cancel()
            return None
        try:
            return get_text(await waiter)
        except asyncio.TimeoutError:
            return None

    async def on_ready(self):
        show("bot", f"Connected as {self.user}")
        show("bot", "Main channel: " + ("OK" if self.get_channel(self.source_id) else "NOT FOUND"))
        dest = self.destination()
        show("bot", "Tad sync channel: " + (f"OK (#{dest.name}), ID for the alts: {dest.id}" if dest else f"NOT FOUND ({DESTINATION_CHANNEL_ID})"))
        show("bot", "Alt channels: " + (", ".join(c.name for c in self.alts()) or "none"))
        await self.catch_up()

    async def on_message(self, message):
        channel_id, text = message.channel.id, get_text(message)
        if channel_id == self.source_id:
            source = "main"
        elif channel_id == DESTINATION_CHANNEL_ID:
            source = "tadsync"
        elif any(c.id == channel_id for c in self.alts()):
            source = message.channel.name
        else:
            return
        if text and self.log_filter in ("all", source):
            show(source, text)
        if source not in ("main", "tadsync"):
            self.note_alt(message.channel, text)
            self.watch_start(message.channel, text)
            if message.content.strip().lower() == self.prefix(message.channel) + "vip":
                self.vip_task = asyncio.create_task(self.vip_alt(message.channel))
        # This same bot posts the status messages, so its own messages are not ignored.
        field = self.main_field(text) if source == "main" else None
        if field:
            await self.follow(field)

    def note_alt(self, channel, text):
        """Remember what each alt is doing, for the Alts tab."""
        if text.strip().startswith(self.prefix(channel)):  # a command, not a reply
            return
        info = self.alt_info.setdefault(channel.id, {"field": "", "status": "", "seen": 0})
        info["seen"] = datetime.now(timezone.utc).timestamp()
        found = re.search(r"FieldName1:[ \t]*([^\r\n]+)", text) or re.search(r"Set `FieldName1` to `([^`]+)`", text)
        if found and find_field(found[1]):
            info["field"] = find_field(found[1])
        found = re.search(r"\[\d\d:\d\d:\d\d\] ([^\r\n]+)", text)
        if found:
            info["status"] = found[1].strip()[:60]

    def ui_state(self):
        now, alts = datetime.now(timezone.utc).timestamp(), []
        for channel in self.alts():
            info = self.alt_info.get(channel.id, {})
            alts.append({"name": channel.name, "field": info.get("field", ""), "status": info.get("status", ""),
                         "ago": int(now - info["seen"]) if info.get("seen") else -1, "busy": channel.id in self.busy})
        return {"ready": self.is_ready(), "alts": alts, "follow": self.follow_mode, "auto": self.auto,
                "patterns": sorted({*BUILT_IN, *local_patterns()}, key=str.lower), "log": list(recent)[-12:]}

    async def ui_loop(self):
        """Publish the state every second and run the commands the Alts tab leaves."""
        tasks = set()

        async def run(line):
            print(f"> {line}")
            try:
                await self.command(line)
            except Exception as error:  # a failed command must not close the console
                show("error", repr(error))

        try:
            UI_DIR.mkdir(exist_ok=True)
            for old in UI_DIR.glob("cmd-*"):  # left from another time
                old.unlink()
        except OSError as error:
            show("error", f"The Alts tab is not available: {error}")
            return
        while True:
            try:
                for path in sorted(UI_DIR.glob("cmd-*.txt")):
                    line = path.read_text(encoding="utf-8", errors="replace").strip()[:150]
                    path.unlink()
                    if line and line.split()[0].lower() not in ("exit", "reload"):
                        task = asyncio.create_task(run(line))
                        tasks.add(task)
                        task.add_done_callback(tasks.discard)
                temp = UI_STATE.with_suffix(".tmp")
                temp.write_text(json.dumps(self.ui_state()), encoding="utf-8")
                temp.replace(UI_STATE)
            except OSError:  # Petal is reading it right now, next second
                pass
            await asyncio.sleep(1)

    def watch_start(self, channel, text):
        """Start the alt when Petal opens, but not when it reloads after a stop."""
        now = asyncio.get_running_loop().time()
        if re.search(r"Stopping Macro|End: Macro", text) or text.strip().lower() == self.prefix(channel) + "stop":
            self.stopped[channel.id] = now
        elif "Connected to Discord!" in text and self.auto and channel.id not in self.busy | self.starting:
            if now - self.stopped.get(channel.id, -STOP_WINDOW) >= STOP_WINDOW:
                self.starting.add(channel.id)
                self.start_task = asyncio.create_task(self.auto_start(channel))

    async def auto_start(self, channel):
        try:
            await asyncio.sleep(AUTO_START_DELAY)
            if self.auto:
                show(channel.name, "Petal opened, starting the macro")
                await self.send(channel, self.prefix(channel) + "start")
        finally:
            self.starting.discard(channel.id)

    async def follow(self, field, hold=False):
        """hold: an order from the console. Natro Alt Mini keeps it until 'back', normal Natro ignores that line."""
        await self.order(f"FollowTo {field.replace(' ', '')}" + ("\nHold" if hold else ""))

    async def order(self, text):
        dest = self.destination()
        if dest is None:
            show("error", "Tad sync channel not found")
        elif await self.send(dest, text):
            show("bot", f"Sent: {text}")

    async def order_alts(self, targets, text):
        """Order for some alts. Only Natro Alt Mini reads it."""
        for channel in targets:
            number = re.findall(r"\d+", channel.name)[:1]
            if number:
                await self.order(text.format(int(number[0])))
            else:
                show(channel.name, "This channel has no number, the order was not sent")

    async def check_alt(self, channel):
        # An alt set up from the new window uses "!". Try both the first time and remember the one that answers
        known = str(channel.id) in self.alt_prefixes
        for sign in [self.prefix(channel)] if known else dict.fromkeys([ALT_PREFIX, PREFIX]):
            reply = await self.ask(channel, f"{sign}get FieldName1", r"FieldName1:|can use commands", 15 if known else 8)
            if reply is not None:
                if not known:
                    self.alt_prefixes[str(channel.id)] = sign
                    save_setting("alt_prefixes", self.alt_prefixes)
                break
        if reply is None:
            show(channel.name, "NO REPLY (Petal is closed or not set up)")
        elif "can use commands" in reply:
            show(channel.name, "CONNECTED, but it rejects commands from this bot (Petal has a fixed command user)")
        else:
            show(channel.name, "CONNECTED, field: " + reply.split("FieldName1:")[-1].strip())

    async def set_prefix(self, channel, new):
        if channel.id in self.busy:
            show(channel.name, "Already busy, please wait")
            return
        self.busy.add(channel.id)
        try:
            done = re.escape(f"Set `{new}` as your command prefix")
            # Also try the other prefixes, in case it was changed from Discord or Natro
            for old in dict.fromkeys([self.prefix(channel), PREFIX, new]):
                reply = await self.ask(channel, f"{old}prefix {new}", done + r"|can use commands", 10)
                if reply is None:
                    continue
                if "can use commands" in reply:
                    show(channel.name, "Prefix not changed: Petal has a fixed command user")
                    return
                self.alt_prefixes[str(channel.id)] = new
                save_setting("alt_prefixes", self.alt_prefixes)
                show(channel.name, f"DONE, commands now start with {new}")
                return
            show(channel.name, f"NO REPLY, prefix not changed. Open its Petal and repeat: prefix {new}")
        finally:
            self.busy.discard(channel.id)

    async def move_alt(self, channel, field):
        if channel.id in self.busy:
            show(channel.name, "Already moving, please wait")
            return
        self.busy.add(channel.id)
        try:
            reply = await self.ask(channel, f"{self.prefix(channel)}set FieldName1 {field}", r"Set `|not an acceptable|can use commands", 15)
            if reply is None or "Set `" not in reply:
                show(channel.name, "Field not changed: " + (reply or "no reply"))
                return
            # Natro reloads on stop and posts a message once it is ready again
            if await self.ask(channel, f"{self.prefix(channel)}stop", r"Connected to Discord", 60) is None:
                show(channel.name, f"Field changed to {field}, but Petal did not come back in time. Use: start {channel.name}")
                return
            await asyncio.sleep(5)
            reply = await self.ask(channel, f"{self.prefix(channel)}start", r"Starting Macro|already been started|not found", 15)
            show(channel.name, f"DONE, going to {field}" if reply and "not found" not in reply else f"Field changed to {field}, but it did not start. Use: start {channel.name}")
        finally:
            self.busy.discard(channel.id)

    async def vip_alt(self, channel):
        """Close Roblox and reconnect to the Private Server set in Petal."""
        if channel.id in self.busy:
            show(channel.name, "Already busy, please wait")
            return
        self.busy.add(channel.id)
        # Natro posts "Attempting: Private Server" when it opens Roblox again
        joining = asyncio.create_task(self.ask(channel, None, r"Attempting: ", 150))
        try:
            reply = await self.ask(channel, f"{self.prefix(channel)}rejoin", r"Rejoining|not found|can use commands", 15)
            if reply is None or "Rejoining" not in reply:
                show(channel.name, "VIP failed: " + (reply or "no reply (is Petal open?)"))
                return
            await asyncio.sleep(3)
            # If the macro was stopped, starting it is what makes Natro reconnect
            await self.ask(channel, f"{self.prefix(channel)}start", r"Starting Macro|already been started|not found", 15)
            reply = await joining
            if reply is None:
                show(channel.name, "Roblox was closed, but Petal did not reopen it. Check its RDP")
            elif "Private Server" in reply:
                show(channel.name, "Joining the VIP server")
            else:
                show(channel.name, "NOT joining the VIP server. Set Private Server Link in Petal > Settings")
        finally:
            joining.cancel()
            self.busy.discard(channel.id)

    async def command(self, line):
        """Run a console command. Returns False to exit."""
        words = line.split()
        if not words:
            return True
        name, args = words[0].lower(), words[1:]
        if name == "exit":
            return False
        if name == "reload":
            if self.busy or self.starting:
                print("  Busy, try again in a moment")
            else:
                self.reload_requested.set()
            return True
        if name == "help":
            print(HELP)
        elif name == "fields":
            print("  " + ", ".join(FIELDS))
        elif name == "vip":
            targets = self.pick(args[0]) if len(args) == 1 else []
            if targets:
                await asyncio.gather(*(self.vip_alt(c) for c in targets))
            else:
                print("  Usage: vip <alt|all>   Example: vip 1")
        elif name == "patterns":
            print("  Yours (patterns folder): " + (", ".join(local_patterns()) or "none"))
            print("  Built into Petal: " + ", ".join(BUILT_IN))
        elif name == "pattern":
            await self.pattern_command(args)
        elif name == "alts":
            alts = self.alts()
            if alts:
                await asyncio.gather(*(self.check_alt(c) for c in alts))
            else:
                print("  No alt channels found")
        elif name == "go":
            targets = self.pick(args[-1]) if len(args) > 1 else []
            field = find_field("".join(args[:-1] if targets else args))
            if not field:
                print("  Usage: go <field> [alt|all]   Example: go bamboo   or   go bamboo 2   (list: fields)")
            elif targets and args[-1].lower() != "all":
                await self.order_alts(targets, "AltGo {} " + field.replace(" ", ""))
            else:
                await self.follow(field, hold=True)
        elif name == "back":
            value = args[0].lower() if len(args) == 1 else ""
            targets = self.pick(value) if value else []
            if value == "all":
                await self.order("AltBack all")
            elif targets:
                await self.order_alts(targets, "AltBack {}")
            else:
                print("  Usage: back <alt|all>   Example: back 2   or   back all")
        elif name == "move":
            field = find_field("".join(args[:-1]))
            targets = self.pick(args[-1]) if args else []
            if field and targets:
                await asyncio.gather(*(self.move_alt(c, field) for c in targets))
            else:
                print("  Usage: move <field> <alt|all>   Example: move pine 1")
        elif name in ("start", "stop", "pause", "rejoin", "ss"):
            value = args[0].lower() if len(args) == 1 else ""
            main_channel = self.get_channel(self.source_id)
            if value in ("main", "everything") and main_channel:
                targets = [main_channel] + (self.alts() if value != "main" else [])
            else:
                targets = self.pick(value) if value else []
            if targets:
                await asyncio.gather(*(self.send(c, self.prefix(c) + name) for c in targets))
            else:
                print(f"  Usage: {name} <alt|all|main|everything>   Example: {name} 1   or   {name} all")
        elif name == "follow":
            value = args[0].lower() if args else ""
            if value in FOLLOW_MODES:
                self.follow_mode = value
                save_setting("follow", value)
            elif value:
                print("  Usage: follow <boost|all|off>")
            print(f"  Following the main: {self.follow_mode}")
        elif name == "prefix":
            alts = self.alts()
            if len(args) == 1 and re.fullmatch(PREFIX_CHARS, args[0]) and alts:
                await asyncio.gather(*(self.set_prefix(c, args[0]) for c in alts))
            else:
                if args:
                    print("  Usage: prefix <symbol>   Example: prefix !")
                print("  " + ", ".join([f"main: {self.main_prefix}", *(f"{c.name}: {self.prefix(c)}" for c in alts)]))
        elif name == "auto":
            if args and args[0].lower() in ("on", "off"):
                self.auto = args[0].lower() == "on"
            print(f"  Auto start: {'on' if self.auto else 'off'}")
        elif name == "logs":
            value = args[0].lower() if args else ""
            picked = self.pick(value) if value != "all" else []
            if value == "all":
                self.log_filter = "all"
            elif value in ("off", "main", "tadsync"):
                self.log_filter = value
            elif len(picked) == 1:
                self.log_filter = picked[0].name
            else:
                print("  Usage: logs <alt|main|tadsync|all|off>")
                return True
            print(f"  Showing logs: {self.log_filter}")
        else:
            print("  Unknown command. Type: help")
        return True


async def console(client):
    await client.wait_until_ready()
    if not client.was_reloaded:
        print(HELP)
    session, tasks = PromptSession("> "), set()
    client.session = session

    async def run(line):
        try:
            await client.command(line)
        except Exception as error:  # a failed command must not close the console
            show("error", repr(error))

    while True:
        try:
            line = await session.prompt_async()
        except (EOFError, KeyboardInterrupt):
            return
        if line.strip().lower() == "exit":
            return
        task = asyncio.create_task(run(line))
        tasks.add(task)
        task.add_done_callback(tasks.discard)


async def main():
    token, source_id, main_prefix = read_config(CONFIG)
    handler = RotatingFileHandler(HERE / "tadsync.log", maxBytes=1_000_000, backupCount=2, encoding="utf-8")
    file_log.addHandler(handler)
    file_log.setLevel(logging.INFO)
    file_log.propagate = False
    with patch_stdout():
        discord.utils.setup_logging(level=logging.WARNING)
        async with TadSync(source_id, main_prefix) as client:
            client.load_state()
            client.was_reloaded = client.reloaded_at is not None
            bot = asyncio.create_task(client.start(token))
            ui = asyncio.create_task(console(client))
            watcher = asyncio.create_task(client.watch_code())
            tab = asyncio.create_task(client.ui_loop())
            reload = asyncio.create_task(client.reload_requested.wait())
            await asyncio.wait({bot, ui, reload}, return_when=asyncio.FIRST_COMPLETED)
            reloading = client.reload_requested.is_set()
            if reloading:
                client.save_state()
            for task in (ui, watcher, reload, tab):
                task.cancel()
            UI_STATE.unlink(missing_ok=True)
            if bot.done():
                bot.result()
            else:
                await client.close()
                bot.cancel()
                await asyncio.gather(bot, ui, return_exceptions=True)
    return RELOAD_EXIT_CODE if reloading else 0


if __name__ == "__main__":
    try:
        sys.exit(asyncio.run(main()))
    except (OSError, ValueError) as error:
        sys.exit(f"Setup or connection error: {error}")
    except discord.PrivilegedIntentsRequired:
        sys.exit("Turn on Message Content Intent for the main bot (Developer Portal > Bot)")
    except discord.LoginFailure:
        sys.exit("Discord rejected the main's token. Check it in Petal")
    except KeyboardInterrupt:
        pass
