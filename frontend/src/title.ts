import { useEffect } from "react";

/** For the tabs and the history of the browser. */
export function useTitle(title: string, place = "Revenue booking") {
  useEffect(() => {
    document.title = `${title} · ${place}`;
  }, [title, place]);
}
