// Chat-completions counterpart of Flexpa's OpenAiResponsesWithRecursiveToolCallsProvider.ts,
// for local OpenAI-compatible servers (mlx-lm, mlx-vlm), which have no Responses API.
// Calls the model, runs every requested tool through config.functionToolCallbacks, sends the
// results back, and repeats until the model answers without a tool call or max_tool_calls rounds
// are used. Like Flexpa's provider, it returns the last assistant text (or the last tool call).
export default class ChatCompletionsWithRecursiveToolCalls {
  constructor(options = {}) {
    this.config = options.config || {};
    this.label = options.label;
  }

  id() {
    return `local-tools:${this.config.model}`;
  }

  async chat(messages) {
    const { apiBaseUrl, model, tools, extraBody = {}, ...rest } = this.config;
    const body = {
      model,
      messages,
      tools: tools.map((t) => ({ type: 'function', function: t })),
      tool_choice: 'auto',
      temperature: rest.temperature,
      top_p: rest.top_p,
      max_tokens: rest.max_tokens,
      ...extraBody,
    };
    const res = await fetch(`${apiBaseUrl}/chat/completions`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: 'Bearer local' },
      body: JSON.stringify(body),
      signal: AbortSignal.timeout(Number(process.env.REQUEST_TIMEOUT_MS || 1800000)),
    });
    if (!res.ok) throw new Error(`HTTP ${res.status}: ${(await res.text()).slice(0, 500)}`);
    return res.json();
  }

  async callApi(prompt) {
    const callbacks = this.config.functionToolCallbacks || {};
    const maxRounds = this.config.max_tool_calls ?? 10;
    const messages = [{ role: 'user', content: prompt }];
    const usage = { prompt: 0, completion: 0, total: 0 };
    let output = '';
    let toolCalls = 0;
    try {
      for (let depth = 0; ; depth++) {
        const data = await this.chat(messages);
        usage.prompt += data.usage?.prompt_tokens || 0;
        usage.completion += data.usage?.completion_tokens || 0;
        usage.total += data.usage?.total_tokens || 0;
        const msg = data.choices[0].message;
        const calls = msg.tool_calls || [];
        output = msg.content || (calls.length ? JSON.stringify(calls[calls.length - 1]) : '');
        if (calls.length === 0 || depth >= maxRounds) {
          return { output, tokenUsage: usage, metadata: { depth, toolCalls } };
        }
        messages.push({ role: 'assistant', content: msg.content || '', tool_calls: calls });
        for (const call of calls) {
          toolCalls++;
          const fn = callbacks[call.function.name];
          let result;
          try {
            result = fn ? await fn(call.function.arguments) : `error: unknown tool ${call.function.name}`;
          } catch (err) {
            result = `error: ${err}`;
          }
          messages.push({ role: 'tool', tool_call_id: call.id, content: String(result) });
        }
      }
    } catch (err) {
      return { error: `local tool loop: ${err}`, output, tokenUsage: usage };
    }
  }
}
