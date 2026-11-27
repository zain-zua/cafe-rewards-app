// Reading a café's Firestore from the website build, signed out, through
// Firestore's REST API (no packages needed). firestore.rules decide what
// a signed-out reader may see: the menu items on sale and the offers that
// are switched on.

/** Turns one Firestore REST value ({ stringValue: 'x' } etc.) into plain JS. */
function plain(value) {
  if (value == null) return undefined;
  if ('stringValue' in value) return value.stringValue;
  if ('integerValue' in value) return Number(value.integerValue);
  if ('doubleValue' in value) return value.doubleValue;
  if ('booleanValue' in value) return value.booleanValue;
  if ('timestampValue' in value) return value.timestampValue;
  if ('arrayValue' in value) return (value.arrayValue.values ?? []).map(plain);
  return undefined;
}

/** A Firestore REST document -> { id, ...fields }. */
export function fromRestDocument(document) {
  const fields = Object.fromEntries(
    Object.entries(document.fields ?? {}).map(([key, value]) => [key, plain(value)]),
  );
  return { id: document.name.split('/').pop(), ...fields };
}

const baseUrl = (projectId) =>
  `https://firestore.googleapis.com/v1/projects/${projectId}/databases/(default)/documents`;

async function request(url, options) {
  const response = await fetch(url, options);
  if (!response.ok) {
    throw new Error(`Firestore said ${response.status}: ${(await response.text()).slice(0, 300)}`);
  }
  return response.json();
}

/** Every document in a collection (only for collections anyone may read). */
export async function listAll(projectId, collectionId) {
  const body = await request(`${baseUrl(projectId)}/${collectionId}?pageSize=300`);
  return (body.documents ?? []).map(fromRestDocument);
}

/** The documents in a collection whose boolean [field] is true. */
export async function whereTrue(projectId, collectionId, field) {
  const results = await request(`${baseUrl(projectId)}:runQuery`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      structuredQuery: {
        from: [{ collectionId }],
        where: {
          fieldFilter: { field: { fieldPath: field }, op: 'EQUAL', value: { booleanValue: true } },
        },
      },
    }),
  });
  return results.filter((r) => r.document).map((r) => fromRestDocument(r.document));
}
