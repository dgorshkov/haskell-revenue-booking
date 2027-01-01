import "@fontsource-variable/inter/wght.css";
import "@mantine/core/styles.css";
import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import { Provider } from "react-redux";
import { BrowserRouter } from "react-router";
import { App } from "./App";
import { Look } from "./Look";
import { makeStore } from "./store";

const root = document.getElementById("root");
if (!root) throw new Error("index.html has no #root");

createRoot(root).render(
  <StrictMode>
    <Look>
      <Provider store={makeStore()}>
        <BrowserRouter>
          <App />
        </BrowserRouter>
      </Provider>
    </Look>
  </StrictMode>,
);
