import pytest

from script.deploy_raffle import deploy_raffle
from script.deploy_vrf_coordinator import deploy_vrf
from contracts.mocks import vrf_coordinator_v2_5

from moccasin.config import get_active_network
from eth_utils import to_wei
import boa


STARTING_BALANCE = to_wei(1000, "ether")

@pytest.fixture(scope="function")
def raffle():
    return deploy_raffle()
    
@pytest.fixture(scope="function")
def owner(raffle):
    return raffle.owner()

#@pytest.fixture(scope="session")
#def vrf():
#    return deploy_vrf()
    
@pytest.fixture(scope="function")
def vrf(raffle):
    vrf_address = raffle.VRF_COORDINATOR()    
    return vrf_coordinator_v2_5.at(vrf_address)
    
@pytest.fixture(scope="function")
def user():
    with boa.env.prank(boa.env.eoa):
        boa.env.set_balance(boa.env.eoa, STARTING_BALANCE)
        yield boa.env.eoa

@pytest.fixture(scope="function")
def raffle_entered(user, raffle):
    raffle_entrance_fee = raffle.entrance_fee()
    with boa.env.prank(user):  # Add this line
        raffle.enter_raffle(value=raffle_entrance_fee)
    return raffle


    
#@pytest.fixture(scope="function")
#def randomwords(vrf, raffle_entered):
#    return raffle.rawFulfillRandomWords(0, raffle_entered.address)    