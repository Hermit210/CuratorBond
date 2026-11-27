import { createConfig, http } from "wagmi";
import { anvil } from "wagmi/chains";
import { injected } from "wagmi/connectors";

const rpcUrl = import.meta.env.VITE_RPC_URL || "http://127.0.0.1:8545";

export const SUPPORTED_CHAIN = anvil;

export const wagmiConfig = createConfig({
  chains: [anvil],
  connectors: [injected()],
  transports: {
    [anvil.id]: http(rpcUrl),
  },
});
