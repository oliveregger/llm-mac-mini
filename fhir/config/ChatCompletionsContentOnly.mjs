// Plain chat-completions provider that returns only message.content.
// Needed for models that always reason (Muse Glimmer via Ollama): promptfoo 0.113.3's built-in
// openai:chat provider returns message.reasoning instead of the answer whenever that field is set.
export default class ChatCompletionsContentOnly {
  constructor(options = {}) {
    this.config = options.config || {};
    this.label = options.label;
  }

  id() {
    return `local-chat:${this.config.model}`;
  }

  async callApi(prompt) {
    const { apiBaseUrl, model, temperature, top_p, max_tokens, extraBody = {} } = this.config;
    try {
      const res = await fetch(`${apiBaseUrl}/chat/completions`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Authorization: 'Bearer local' },
        body: JSON.stringify({ model, messages: [{ role: 'user', content: prompt }], temperature, top_p, max_tokens, ...extraBody }),
        signal: AbortSignal.timeout(Number(process.env.REQUEST_TIMEOUT_MS || 1800000)),
      });
      if (!res.ok) return { error: `HTTP ${res.status}: ${(await res.text()).slice(0, 500)}` };
      const data = await res.json();
      const usage = data.usage || {};
      return {
        output: data.choices[0].message.content || '',
        tokenUsage: { prompt: usage.prompt_tokens || 0, completion: usage.completion_tokens || 0, total: usage.total_tokens || 0 },
        metadata: { finishReason: data.choices[0].finish_reason },
      };
    } catch (err) {
      return { error: `local chat: ${err}` };
    }
  }
}
