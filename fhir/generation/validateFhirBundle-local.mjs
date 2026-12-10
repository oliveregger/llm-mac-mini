// Copy of Flexpa's tools/validateFhirBundle.mjs using validate-local.mjs.
import { validate } from './validate-local.mjs';

export default async function validateFhirBundle(bundle) {
  const response = await validate(JSON.stringify(JSON.parse(bundle).bundle));
  if (response.length > 0) {
    return JSON.stringify(response);
  }
  return `No errors found. Here is the bundle: ${JSON.stringify(JSON.parse(bundle).bundle)}`;
}
