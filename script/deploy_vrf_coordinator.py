from eth_utils import to_wei
from moccasin.boa_tools import VyperContract

from contracts.mocks import vrf_coordinator_v2_5

MOCK_GAS_PRICE_LINK = int(1e9)
MOCK_BASE_FEE = to_wei(0.25, "ether")
# LINK / ETH price
MOCK_WEI_PER_UINT_LINK = int(4e15)


def deploy_vrf() -> VyperContract:

    print("Deploying VRF Coordinator v2.5 Mock...")
    print(f"Gas Price LINK: {MOCK_GAS_PRICE_LINK}")
    print(f"Base Fee: {MOCK_BASE_FEE}")
    print(f"Wei Per Unit LINK: {MOCK_WEI_PER_UINT_LINK}")
    
    vrf_coordinator = vrf_coordinator_v2_5.deploy(
        MOCK_GAS_PRICE_LINK, MOCK_BASE_FEE, MOCK_WEI_PER_UINT_LINK
    )
    
    print(f"VRF Coordinator v2.5 mock deployed to: {vrf_coordinator.address}")
    print()
    return vrf_coordinator


def moccasin_main():
    return deploy_vrf()