// Flexpa's config-multi-turn-tool-use.js for the local models: same prompt, tool and assertions,
// with the chat-completions tool loop (ChatCompletionsWithRecursiveToolCalls.mjs) and the local validator.
import validateFhirBundle from './validateFhirBundle-local.mjs';

const tools = [
  {
    name: 'validate_fhir_bundle',
    description:
      'Validate a FHIR bundle - you should use this tool recursively to fix errors, using it again after you have called it to ensure that FHIR resources are fully valid after making changes',
    parameters: {
      type: 'object',
      properties: { bundle: { type: 'object', description: 'The FHIR bundle to validate' } },
      required: ['bundle'],
    },
  },
];

const common = {
  id: 'file://./ChatCompletionsWithRecursiveToolCalls.mjs',
  transform: 'file://./markdown-transformer.js',
};
const toolConfig = { tools, functionToolCallbacks: { validate_fhir_bundle: validateFhirBundle }, max_tool_calls: 10, max_tokens: 8192 };

/** @type {import('promptfoo').TestSuiteConfig} */
const config = {
  description: 'FHIR Bundle Generation (Multi Turn Tool Use, local models)',

  providers: [
    {
      ...common,
      label: 'apertus-1.5-8b',
      config: {
        ...toolConfig,
        apiBaseUrl: 'http://127.0.0.1:8080/v1',
        model: 'm1rkocasu/Apertus-v1.5-8B-MLX-8bit',
        temperature: 0.8,
        top_p: 0.9,
        extraBody: { chat_template_kwargs: { enable_thinking: false } },
      },
    },
    {
      ...common,
      label: 'qwen3.6-35b-a3b',
      config: {
        ...toolConfig,
        apiBaseUrl: 'http://127.0.0.1:8081/v1',
        model: 'mlx-community/Qwen3.6-35B-A3B-4bit',
        temperature: 0.7,
        top_p: 0.8,
        extraBody: { top_k: 20, presence_penalty: 1.5, chat_template_kwargs: { enable_thinking: false } },
      },
    },
    {
      ...common,
      label: 'qwen4-35b-a3b',
      config: {
        ...toolConfig,
        apiBaseUrl: 'http://127.0.0.1:8086/v1',
        model: 'mlx-community/Qwen4-35B-A3B-4bit-text',
        temperature: 0.7,
        top_p: 0.8,
        extraBody: { top_k: 20, presence_penalty: 1.5, chat_template_kwargs: { enable_thinking: false } },
      },
    },
    {
      ...common,
      label: 'muse-glimmer-1.5-30b',
      config: {
        ...toolConfig,
        apiBaseUrl: 'http://127.0.0.1:11434/v1',
        model: 'muse-eval', // Ollama variant: 131072 context, reasoning at its lowest level
        temperature: 1.0,
        top_p: 0.95,
        extraBody: { top_k: 64 },
      },
    },
  ],

  prompts: [
    {
      label: 'Unstructured Note to FHIR',
      raw: `You are a health informaticist expert in FHIR. 
You will receive unstructured notes and you need to structure them into FHIR resources.
You must only include data that is present in the note.
You must only return a valid FHIR JSON Bundle, with the appropriate resources, with no additional explanation.
You may include multiple resources in the bundle.
You must follow the FHIR R4 specification.
You mut not include a meta element in the resources.
When generating a CodeableConcept, you must include a coding element with a system, code, and display.
When generating a CodeableConcept, you must use a display matching what is expected by the CodeSystem.
Each entry in a Bundle must have a fullUrl which is the identity of the resource in the entry.
The id of a resource must be a valid UUID in lowercase.

You have access to a validator tool that will validate the FHIR bundle.
You should use this tool recursively to fix errors, using it again after you have called it to ensure that FHIR resources are fully valid after making changes.

Include the FHIR JSON bundle in your final response.
<note>
{{note}}
</note>`,
    },
  ],

  defaultTest: {
    assert: [
      { type: 'is-json' },
      { type: 'javascript', value: 'file://../../assertions/isBundle.mjs' },
      { type: 'javascript', value: 'file://../../assertions/metaElementMissing.mjs' },
      { type: 'javascript', value: 'file://./validate-local.mjs' },
    ],
  },

  tests: ['file://tests.yaml'],
};

export default config;
