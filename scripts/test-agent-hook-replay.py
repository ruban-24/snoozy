#!/usr/bin/env python3
"""Runs each generated Grok Build (desktop and grok), Antigravity, Qwen, and Kimi hook
command the way its agent would, in a throwaway home, and checks the board after every event."""
import json, os, subprocess, sys, tempfile, tomllib

cli = os.path.abspath(sys.argv[1])
home = tempfile.mkdtemp(prefix="letitbrew-agent-replay.", dir="/tmp")
env = dict(os.environ, LETITBREW_TEST_HOME=home, CFFIXED_USER_HOME=home)
def run(*a, **k): return subprocess.run([cli,*a], env=env, capture_output=True, text=True, **k)
os.makedirs(f"{home}/.cursor"); os.makedirs(f"{home}/.grok"); os.makedirs(f"{home}/.gemini/config"); os.makedirs(f"{home}/.qwen"); os.makedirs(f"{home}/.kimi-code")
open(f"{home}/.cursor/hooks.json","w").write('{"version":1,"hooks":{"stop":[{"command":"true","timeout":1}]}}\n')
open(f"{home}/.gemini/config/hooks.json","w").write('{"mine":{"enabled":true,"Stop":[{"type":"command","command":"true"}]}}\n')
open(f"{home}/.qwen/settings.json","w").write('{"model":{"name":"q"}}\n')
open(f"{home}/.kimi-code/config.toml","w").write('default_model = "k"\n\n[loop_control]\nmax_steps = 5\n')
for a in "cursor antigravity qwen kimi".split():
    r = run("install", a); assert r.returncode==0, r
doc = run("doctor").stdout; print(*[l for l in doc.splitlines() if l.split(":")[0] in ("Grok Build","Antigravity","Qwen Code","Kimi Code")], sep="\n")
cursor = json.load(open(f"{home}/.cursor/hooks.json"))["hooks"]
grok = json.load(open(f"{home}/.grok/hooks/snoozy.json"))["hooks"]
assert all("hook cursor" in grok[e][0]["hooks"][0]["command"] for e in grok)
antigravity = json.load(open(f"{home}/.gemini/config/hooks.json"))
assert antigravity["mine"]["Stop"][0]["command"]=="true"
qwen = json.load(open(f"{home}/.qwen/settings.json"))["hooks"]
kimi = tomllib.load(open(f"{home}/.kimi-code/config.toml","rb"))
assert kimi["default_model"]=="k" and kimi["loop_control"]["max_steps"]==5
kimi_by_event = {t["event"]:t["command"] for t in kimi["hooks"]}
def cmd(agent, event):
    if agent=="cursor": return next(e["command"] for e in cursor[event] if "__snoozy_cursor_hook" in e["command"])
    if agent=="kimi": return kimi_by_event[event]
    if agent=="grok": return grok[event][0]["hooks"][0]["command"]
    if agent=="antigravity":
        entry = antigravity["snoozy"][event][0]
        return entry["hooks"][0]["command"] if "hooks" in entry else entry["command"]
    return qwen[event][0]["hooks"][0]["command"]
def status():
    return {s["tool"]:(s["state"],s.get("detail")) for s in json.loads(run("status","--json").stdout)["sessions"]}
def fire(agent, event, **payload):
    p = subprocess.run(["/bin/sh","-c",cmd(agent,event)], input=json.dumps(payload), env=env, capture_output=True, text=True)
    assert p.returncode==0, (agent,event,p)
    return p.stdout
base = {"session_id":"s1","cwd":"/work/app","hook_event_name":"x"}
grokbase = {"sessionId":"g1","session_id":"g1","cwd":"/work/app"}
agy = {"conversationId":"c1","rootConversationId":"c1","cwd":"","workspacePaths":["/work/app"]}
out=[]
def step(agent,event,**extra):
    pl = {"conversation_id":"c1","workspace_roots":["/work/app"]} if agent=="cursor" else dict(agy) if agent=="antigravity" else dict(grokbase) if agent=="grok" else dict(base)
    pl.update(extra); so=fire(agent,event,**pl); st=status().get("cursor" if agent=="grok" else agent)
    assert agent!="grok" or so=="", so
    print(f"{agent:7} {event:20} {str(extra.get('notification_type') or extra.get('notificationType') or extra.get('tool_name') or extra.get('toolName') or ''):18} -> {st} stdout={so!r}")
    return st
print("--- Grok Build (desktop)"); assert step("cursor","beforeSubmitPrompt")[0]=="working"; assert step("cursor","postToolUse",tool_name="Shell")[0]=="working"; assert step("cursor","stop",status="aborted")[0]=="idle"; assert step("cursor","postToolUse",tool_name="Shell")[0]=="idle"; assert step("cursor","sessionEnd",reason="user_close") is None
print("--- Grok Build (grok)"); assert step("grok","SessionStart",source="new")[0]=="idle"; assert step("grok","UserPromptSubmit")[0]=="working"; assert step("grok","PreToolUse",toolName="run_terminal_command")[0]=="working"; assert step("grok","Notification",notificationType="permission_prompt")==("awaiting_input","waiting-approval"); assert step("grok","PostToolUse",toolName="run_terminal_command")[0]=="working"; assert step("grok","PreToolUse",toolName="ask_user_question")==("awaiting_input","waiting-question"); assert step("grok","Notification",notificationType="elicitation_dialog")==("awaiting_input","waiting-question"); assert step("grok","PostToolUse",toolName="ask_user_question")[0]=="working"; assert step("grok","Stop",reason="end_turn",backgroundTasks=[],sessionCrons=[])[0]=="idle"; assert step("grok","SessionEnd",reason="shutdown") is None; assert step("grok","Stop",reason="shutdown") is None
print("--- Antigravity"); assert step("antigravity","SessionStart")[0]=="idle"; assert step("antigravity","PreInvocation")[0]=="working"; assert step("antigravity","PreToolUse",toolCall={"name":"read_file"})[0]=="working"; assert step("antigravity","PostToolUse",toolCall={"name":"read_file"})[0]=="working"; assert step("antigravity","PostInvocation")[0]=="working"; assert step("antigravity","Stop",fullyIdle=False,continuationActive=False)[0]=="working"; assert step("antigravity","Stop",conversationId="child",rootConversationId="c1",fullyIdle=True)[0]=="working"; assert [x["tool"] for x in json.loads(run("status","--json").stdout)["sessions"]].count("antigravity")==1; assert step("antigravity","Stop",fullyIdle=True,continuationActive=False)[0]=="idle"; assert step("antigravity","PostInvocation")[0]=="idle"; assert step("antigravity","PreToolUse",toolCall={"name":"ask_question"})==("awaiting_input","waiting-question"); assert step("antigravity","PostToolUse",toolCall={"name":"ask_question"})[0]=="working"
assert fire("antigravity","PreToolUse",**agy)=="" and fire("antigravity","Stop",**agy)=='{"decision":""}\n' and fire("antigravity","PostToolUse",**agy)=="{}\n"
print("--- Qwen"); assert step("qwen","SessionStart",source="startup")[0]=="idle"; assert step("qwen","UserPromptSubmit")[0]=="working"; assert step("qwen","PreToolUse",tool_name="run_shell_command",agent_id="sub")[0]=="working"; assert step("qwen","Notification",notification_type="idle_prompt")[0]=="working"; assert step("qwen","Notification",notification_type="permission_prompt")[0]=="awaiting_input"; assert step("qwen","PostToolUse",tool_name="run_shell_command")[0]=="working"; assert step("qwen","PreToolUse",tool_name="run_shell_command")[0]=="working"; assert step("qwen","PostToolUseFailure",tool_name="run_shell_command",is_interrupt=True)[0]=="idle"; assert step("qwen","SessionEnd") is None
print("--- Kimi"); assert step("kimi","UserPromptSubmit")[0]=="working"; assert step("kimi","SessionStart",source="startup")[0]=="working"; assert step("kimi","PermissionRequest",tool_name="Bash",agent_id="main")[0]=="awaiting_input"; assert step("kimi","PermissionResult",tool_name="Bash",agent_id="main")[0]=="working"; assert step("kimi","PermissionRequest",tool_name="Bash",agent_id="main")[0]=="awaiting_input"; assert step("kimi","Interrupt",reason="cancelled")[0]=="idle"; assert step("kimi","PermissionResult",tool_name="Bash",agent_id="main")[0]=="idle"; assert step("kimi","SessionEnd") is None
for a in "cursor antigravity qwen kimi".split():
    r = run("uninstall", a); assert r.returncode==0, r
assert not os.path.exists(f"{home}/.grok/hooks/snoozy.json")
print("after uninstall:", open(f"{home}/.cursor/hooks.json").read().replace("\n"," ")[:90], "|", open(f"{home}/.gemini/config/hooks.json").read().replace("\n"," "), "|", open(f"{home}/.qwen/settings.json").read().replace("\n"," "), "|", repr(open(f"{home}/.kimi-code/config.toml").read()))
subprocess.run(["rm", "-rf", home], check=True)
print("REPLAY PASS")
