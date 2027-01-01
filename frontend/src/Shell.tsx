import { AppShell, Avatar, Burger, Button, CloseButton, Container, Group, Menu, NavLink, ScrollArea, SegmentedControl, Text, TextInput, UnstyledButton, useMantineColorScheme, VisuallyHidden, type MantineColorScheme } from "@mantine/core";
import { useDisclosure } from "@mantine/hooks";
import { IconBook2, IconReportMoney, IconFileInvoice, IconPlus, IconSearch, IconSelector } from "@tabler/icons-react";
import { useEffect, useRef, useState } from "react";
import { Link, NavigationType, Outlet, useLocation, useMatch, useNavigate, useNavigationType } from "react-router";
import { invoicesOf, newInvoiceOf, revenueOf, rulesOf, samePageOf, wholeNumber } from "./address";
import { useCompaniesQuery, useInvoiceQuery } from "./api/api";
import type { CompanyDetail, CompanyId } from "./api/types";
import classes from "./Shell.module.css";

/** What is around every page: the sidebar, and the bar above. */
export function Shell() {
  const [opened, { toggle, close }] = useDisclosure();
  const chosen = useCompanyHere();
  useTopOfPage();
  return (
    <AppShell layout="alt" header={{ height: 56 }} navbar={{ width: 240, breakpoint: "sm", collapsed: { mobile: !opened } }}>
      <AppShell.Header withBorder={false}>
        <Group h="100%" px="md" gap="sm" wrap="nowrap">
          <Burger opened={opened} onClick={toggle} aria-label="Menu" aria-expanded={opened} size="sm" hiddenFrom="sm" />
          {chosen && (
            <>
              <Search key={chosen.id} company={chosen.id} />
              <Button component={Link} to={newInvoiceOf(chosen.id)} leftSection={<IconPlus size={16} />} size="xs" fz="sm" ml="auto">
                New invoice
              </Button>
            </>
          )}
        </Group>
      </AppShell.Header>
      <AppShell.Navbar aria-label="Pages" className={classes.sidebar} data-opened={opened}>
        <Group className={classes.company} wrap="nowrap" gap={4}>
          <CompanyMenu chosen={chosen} onChoose={close} />
          <CloseButton aria-label="Close the menu" onClick={close} hiddenFrom="sm" />
        </Group>
        <AppShell.Section grow component={ScrollArea} p={8}>
          <Text className={classes.label}>Revenue booking</Text>
          {chosen && <Pages chosen={chosen} onChoose={close} />}
        </AppShell.Section>
        <AppShell.Section p={8}>
          <LightOrDark />
        </AppShell.Section>
      </AppShell.Navbar>
      <AppShell.Main className={classes.main}>
        <Container size={1080} px={{ base: "md", sm: "xl" }} pt="lg" pb={64}>
          <Outlet />
        </Container>
      </AppShell.Main>
    </AppShell>
  );
}

/** An invoice names its company only once it has loaded, so until then the one before it stays. */
function useCompanyHere(): CompanyDetail | undefined {
  const inAddress = wholeNumber(useMatch("/companies/:company/*")?.params.company);
  const invoice = wholeNumber(useMatch("/invoices/:invoice")?.params.invoice);
  const { currentData } = useInvoiceQuery(invoice ?? 0, { skip: invoice === undefined });
  const here = inAddress ?? currentData?.companyId;
  const [last, setLast] = useState(here);
  if (here !== undefined && here !== last) setLast(here);
  return useCompaniesQuery().data?.find((detail) => detail.id === (here ?? last));
}

/** Another page starts at its top. Another year of the same page does not, and going back is up to the browser. */
function useTopOfPage() {
  const page = useLocation().pathname.replace(/(revenue|rules)\/\d+$/, "$1");
  const going = useNavigationType();
  const last = useRef(page);
  useEffect(() => {
    if (last.current === page) return;
    last.current = page;
    if (going !== NavigationType.Pop) window.scrollTo(0, 0);
  }, [page, going]);
}

const countries = new Intl.DisplayNames("en", { type: "region" });

function CompanyMenu({ chosen, onChoose }: { chosen: CompanyDetail | undefined; onChoose: () => void }) {
  const companies = useCompaniesQuery().data;
  const location = useLocation();
  if (!companies) return <div className={classes.choice} />;
  return (
    <Menu width={320} position="bottom-start" shadow="md" radius="lg">
      <Menu.Target>
        <UnstyledButton className={classes.choice}>
          {chosen && <Avatar name={chosen.company.name} color="gray.8" variant="filled" size={24} radius="sm" aria-hidden />}
          <Text component="span" size="sm" truncate flex={1}>
            {chosen && <VisuallyHidden>Company:</VisuallyHidden>} {chosen?.company.name ?? "Choose a company"}
          </Text>
          <IconSelector size={16} className={classes.faint} />
        </UnstyledButton>
      </Menu.Target>
      <Menu.Dropdown>
        {companies.map((detail) => (
          <Menu.Item
            key={detail.id}
            component={Link}
            to={samePageOf(detail, location)}
            onClick={onChoose}
            aria-current={detail.id === chosen?.id ? "true" : undefined}
            className={classes.option}
            leftSection={<Avatar name={detail.company.name} color="gray.8" variant="filled" size={32} radius="sm" aria-hidden />}
          >
            <Group justify="space-between" gap="xs" wrap="nowrap">
              <span>{detail.company.name}</span>
              <Text component="span" size="xs" c="dimmed">{countries.of(detail.company.jurisdiction)}</Text>
            </Group>
            <Text component="span" display="block" size="xs" c="dimmed">{detail.company.about}</Text>
          </Menu.Item>
        ))}
      </Menu.Dropdown>
    </Menu>
  );
}

function Pages({ chosen, onChoose }: { chosen: CompanyDetail; onChoose: () => void }) {
  const { pathname } = useLocation();
  const pages = [
    { name: "Revenue", to: revenueOf(chosen), here: pathname.includes("/revenue"), Icon: IconReportMoney },
    { name: "Invoices", to: invoicesOf(chosen.id), here: pathname.includes("/invoices"), Icon: IconFileInvoice },
    { name: "Rules", to: rulesOf(chosen), here: pathname.includes("/rules"), Icon: IconBook2 },
  ];
  return (
    <>
      {pages.map(({ name, to, here, Icon }) => (
        <NavLink
          key={name}
          component={Link}
          to={to}
          label={name}
          leftSection={<Icon size={18} stroke={1.5} />}
          aria-current={here ? "page" : undefined}
          className={classes.page}
          onClick={onChoose}
        />
      ))}
    </>
  );
}

/** Leads to the list, where the search can be changed. */
function Search({ company }: { company: CompanyId }) {
  const [text, setText] = useState("");
  const navigate = useNavigate();
  return (
    <form
      role="search"
      className={classes.search}
      onSubmit={(event) => {
        event.preventDefault();
        const wanted = text.trim();
        setText("");
        void navigate({ pathname: invoicesOf(company), search: wanted && new URLSearchParams({ text: wanted }).toString() });
      }}
    >
      <TextInput
        type="search"
        variant="unstyled"
        aria-label="Search invoices"
        placeholder="Search invoices"
        leftSection={<IconSearch size={16} />}
        value={text}
        onChange={(event) => { setText(event.target.value); }}
      />
    </form>
  );
}

function LightOrDark() {
  const { colorScheme, setColorScheme } = useMantineColorScheme();
  const choices: { value: MantineColorScheme; label: string }[] = [
    { value: "light", label: "Light" },
    { value: "dark", label: "Dark" },
    { value: "auto", label: "System" },
  ];
  return <SegmentedControl fullWidth size="xs" aria-label="Colours" data={choices} value={colorScheme} onChange={setColorScheme} />;
}
