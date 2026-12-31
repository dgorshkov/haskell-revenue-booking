import { render, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { Provider } from "react-redux";
import { MemoryRouter, useLocation } from "react-router";
import { App } from "../App";
import { makeStore } from "../store";
import { answers } from "./examples";
import { fakeApi } from "./fakeApi";

function Address() {
  const { pathname, search } = useLocation();
  return <output aria-label="address">{pathname + search}</output>;
}

/** Open the app at an address, with the example answers and any others. */
export function open(path: string, more: Record<string, unknown> = {}) {
  const api = fakeApi({ ...answers, ...more });
  render(
    <Provider store={makeStore()}>
      <MemoryRouter initialEntries={[path]}>
        <App />
        <Address />
      </MemoryRouter>
    </Provider>,
  );
  return { api, user: userEvent.setup() };
}

export const address = () => screen.getByLabelText("address").textContent;
export const section = (name: string) => screen.findByRole("region", { name });
