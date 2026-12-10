import logging
import time
from collections.abc import Awaitable, Callable
from typing import Any

from langchain.agents.middleware import AgentMiddleware
from langchain.messages import ToolMessage
from langchain.tools.tool_node import ToolCallRequest
from langgraph.types import Command

logger = logging.getLogger("ToolTrace")

_SENSITIVE_KEYS = frozenset({"password", "token", "secret", "api_key", "key", "authorization"})


def _summarize_args(args: Any) -> str:
    if not isinstance(args, dict):
        return str(args)[:120]
    parts = []
    for k, v in args.items():
        if any(s in str(k).lower() for s in _SENSITIVE_KEYS):
            parts.append(f"{k}=***")
        else:
            val_str = str(v)
            if len(val_str) > 80:
                val_str = val_str[:77] + "..."
            parts.append(f"{k}={val_str}")
    return ", ".join(parts)


class ToolTraceMiddleware(AgentMiddleware):
    """Logs every tool call (root agent, subagents, and MCP servers) with latency and status."""

    def wrap_tool_call(
        self,
        request: ToolCallRequest,
        handler: Callable[[ToolCallRequest], ToolMessage | Command],
    ) -> ToolMessage | Command:
        name = request.tool_call.get("name", "unknown")
        args_summary = _summarize_args(request.tool_call.get("args", {}))
        t0 = time.monotonic()
        try:
            result = handler(request)
            ms = int((time.monotonic() - t0) * 1000)
            logger.info(f"[TOOL_TRACE] tool={name} status=ok duration_ms={ms} args=({args_summary})")
            return result
        except Exception as exc:
            ms = int((time.monotonic() - t0) * 1000)
            logger.warning(f"[TOOL_TRACE] tool={name} status=error duration_ms={ms} args=({args_summary}) err={exc}")
            raise

    async def awrap_tool_call(
        self,
        request: ToolCallRequest,
        handler: Callable[[ToolCallRequest], Awaitable[ToolMessage | Command]],
    ) -> ToolMessage | Command:
        name = request.tool_call.get("name", "unknown")
        args_summary = _summarize_args(request.tool_call.get("args", {}))
        t0 = time.monotonic()
        try:
            result = await handler(request)
            ms = int((time.monotonic() - t0) * 1000)
            logger.info(f"[TOOL_TRACE] tool={name} status=ok duration_ms={ms} args=({args_summary})")
            return result
        except Exception as exc:
            ms = int((time.monotonic() - t0) * 1000)
            logger.warning(f"[TOOL_TRACE] tool={name} status=error duration_ms={ms} args=({args_summary}) err={exc}")
            raise
