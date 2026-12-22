"""Whether a model's chat template really carries tools.

A wrong template fails quietly: the model never sees the tools, or its own calls, or what they
gave back, and just answers badly. So once a model is loaded the daemon renders a small
conversation through llama-server (/apply-template) and looks for each part in what comes out.
When one is missing, tools go through the prompt instead (toolcall.prompted), which any template
carries. A model's settings can name another template (chat_template: a file or one of
llama.cpp's own) or choose how tools travel (tool_format: auto | native | prompt).
"""
from __future__ import annotations

import httpx

TOOL, ARG, RESULT, SYSTEM = "zq_lookup", "zq_place_41", "zq_result_77", "zq_system_13"
PROBE = {
    "messages": [
        {"role": "system", "content": SYSTEM},
        {"role": "user", "content": "Look it up."},
        {"role": "assistant", "content": "", "tool_calls": [
            {"id": "call_1", "type": "function", "function": {"name": TOOL, "arguments": f'{{"place": "{ARG}"}}'}}]},
        {"role": "tool", "tool_call_id": "call_1", "content": RESULT},
        {"role": "user", "content": "And then?"}],
    "tools": [{"type": "function", "function": {"name": TOOL, "description": "zq_description_9", "parameters": {
        "type": "object", "properties": {"place": {"type": "string"}}, "required": ["place"]}}}],
}


def judge(prompt: str) -> list[str]:
    """What a rendered probe lost."""
    lost = []
    if SYSTEM not in prompt:
        lost.append("the system prompt")
    if "zq_description_9" not in prompt:
        lost.append("the tools")
    if ARG not in prompt:
        lost.append("its own calls")
    if RESULT not in prompt:
        lost.append("the tools' results")
    return lost


async def check(base: str) -> dict:
    """{"checked", "tools": the template carries them, "lost": […]} for the llama-server at `base`."""
    try:
        async with httpx.AsyncClient(timeout=20) as c:
            r = await c.post(f"{base}/apply-template", json=PROBE)
        if r.status_code == 200:
            lost = judge(str(r.json().get("prompt") or ""))
            return {"checked": True, "tools": not lost, "lost": lost}
        if r.status_code == 404:                      # an older llama-server
            return {"checked": False, "tools": True, "lost": []}
        # The template refused the conversation itself (roles that must take turns, no tool role).
        return {"checked": True, "tools": False, "lost": ["the tools' results"]}
    except (httpx.HTTPError, ValueError):
        return {"checked": False, "tools": True, "lost": []}
