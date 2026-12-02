import { useState } from "react";
import { submitForm } from "./api-example.js";
export default function ContactForm() {
  const [form, setForm] = useState({
    name: "",
    email: "",
    message: "",
  });

  const [status, setStatus] = useState("idle"); // idle | submitting | success | error
  const [error, setError] = useState("");

  function handleChange(event) {
    const { name, value } = event.target;
    setForm((previous) => ({
      ...previous,
      [name]: value,
    }));
  }

  async function handleSubmit(event) {
    event.preventDefault();
    setStatus("submitting");
    setError("");

    try {
      const result = await submitForm(form);
      setStatus("success");
      setForm({ name: "", email: "", message: "" });
      console.log("Saved submission ID:", result.id);
    } catch (err) {
      setStatus("error");
      setError(err.message || "Something went wrong");
    }
  }

  return (
    <form onSubmit={handleSubmit}>
      <h2>Contact us</h2>

      <label htmlFor="name">Name</label>
      <input
        id="name"
        name="name"
        value={form.name}
        onChange={handleChange}
        required
        maxLength={100}
      />

      <label htmlFor="email">Email</label>
      <input
        id="email"
        name="email"
        type="email"
        value={form.email}
        onChange={handleChange}
        required
        maxLength={254}
      />

      <label htmlFor="message">Message</label>
      <textarea
        id="message"
        name="message"
        value={form.message}
        onChange={handleChange}
        required
        maxLength={2000}
      />

      <button type="submit" disabled={status === "submitting"}>
        {status === "submitting" ? "Sending..." : "Submit"}
      </button>

      {status === "success" && <p>Thank you! Your message was submitted.</p>}
      {status === "error" && <p role="alert">{error}</p>}
    </form>
  );
}