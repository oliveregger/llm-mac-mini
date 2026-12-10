// Copy of Flexpa's assertions/validateOperation.mjs with the validator URL taken from
// VALIDATOR_URL (default: the local matchbox 5.0.0, which has the HL7 validator API under /core/validate).
import { randomUUID } from 'crypto';

const URL = process.env.VALIDATOR_URL || 'http://localhost:8095/matchboxv3/core/validate';

export async function validate(modelResponse) {
  const response = await fetch(URL, {
    method: 'POST',
    headers: { accept: 'application/json', 'Content-Type': 'application/json' },
    body: JSON.stringify({
      cliContext: { sv: '4.0.1', ig: ['hl7.fhir.us.core#4.0.0'], locale: 'en' },
      filesToValidate: [{ fileName: 'manually_entered_file.json', fileContent: modelResponse, fileType: 'json' }],
      sessionId: randomUUID(),
    }),
  });
  const data = await response.json();
  return data.outcomes.flatMap((outcome) => outcome.issues).filter((issue) => issue.level === 'ERROR');
}

export default async function evaluate(modelResponse) {
  const response = await validate(modelResponse);
  return response.length === 0 ? true : response;
}
