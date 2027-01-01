import { Badge } from "@mantine/core";
import type { Status } from "../api/types";
import { statusColors, statuses } from "./words";

export const StatusBadge = ({ status }: { status: Status }) => <Badge color={statusColors[status]}>{statuses[status]}</Badge>;
