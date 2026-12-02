// Use a RELATIVE URL in your form. Same ALB serves UI and API, so no CORS and no hard-coded host.
export async function submitForm(data) {
  const res = await fetch("/api/submissions", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(data), // { name, email, message }
  });
  if (!res.ok) throw new Error(`Request failed: ${res.status}`);
  return res.json();
}
