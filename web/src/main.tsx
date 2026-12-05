import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import App from "./App";
import Try from "./Try";
import "@fontsource-variable/geist";
import "@fontsource-variable/geist-mono";
import "./styles.css";

createRoot(document.getElementById("root")!).render(
  <StrictMode>
    {location.pathname.replace(/\/$/, "") === "/try" ? <Try /> : <App />}
  </StrictMode>,
);
