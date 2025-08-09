from contracts import raffle

from moccasin.config import get_active_network
from moccasin.boa_tools import VyperContract
from eth_utils import to_bytes

def deploy_raffle() -> VyperContract:
    
    #print("Hello from deploy raffle!")
    print()
    active_network = get_active_network()
    vrf_coordinator_v2_5 = active_network.manifest_named("vrf_coordinator_v2_5")
    params = active_network.extra_data
    raffle_contract: VyperContract = raffle.deploy(
        params["sub_id"],
        to_bytes(hexstr=params["gas_lane"]),
        params["interval"],
        int(params["entrance_fee"]),
        params["callback_gas_limit"],
        vrf_coordinator_v2_5.address,       
    )
        
    print(f"Raffle contract deployed to {raffle_contract.address}")
    print(f"Active network: {active_network.name}")
    print()

    return raffle_contract

    
def moccasin_main() -> VyperContract:
    #active_network = get_active_network()
    return deploy_raffle()

