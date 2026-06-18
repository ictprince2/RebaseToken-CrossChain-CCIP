# Cross-Chain Rebase Token

1. A protocol that allows user deposit into a vaul, in return recieves a rebase token that represent their underlying balance
2. Rebase token -> balanceOf is dynamic to show the changing balance with time.
   - Balance increases linearly with time
   - mint tokens to our users every time they perform an action (minting , burning, transfering or bridging)
3. Interest rate
   - Individual will set an interest rate or each user based on some global interest rate of the protocol at the time the user deposits into the vault.
   - This global interest rate can only decrease to incentivise/reward early adopters
   - increase token adoption

this is to be in the foundry.toml ,
rpc_endpoints = {sepolia-eth = "", arb-sepolia = "" }
