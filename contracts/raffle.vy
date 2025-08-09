# pragma version 0.4.1

# ------------------------------------------------------------------
#                        NATSPEC META DATA
# ------------------------------------------------------------------
"""
@license MIT
@title raffle
@author Patrick Pekel!
@notice Contract creating a sample raffle - lottery game!!
@dev Implements Chainlink VRFv2.5
"""

# ------------------------------------------------------------------
#                       IMPORT INTERFACES
# ------------------------------------------------------------------
from interfaces import VRFCoordinatorV2_5


# ------------------------------------------------------------------
#                        IMPORT LIBRARIES
# ------------------------------------------------------------------
from snekmate.auth import ownable as ow 


# ------------------------------------------------------------------
#                     IMPORT STORAGE VARIABLES
# ------------------------------------------------------------------
initializes: ow


# ------------------------------------------------------------------
#                         EXPORT FUNCTIONS
# ------------------------------------------------------------------
exports: ow.__interface__


# ------------------------------------------------------------------
#                              ERRORS
# ------------------------------------------------------------------




# ------------------------------------------------------------------
#                        TYPE DECLARATIONS
# ------------------------------------------------------------------
#enum
flag RaffleState:
    OPEN              # Accepting entries
    CALCULATING       # Waiting for randomness


# ------------------------------------------------------------------
#                            CONSTANTS 
# ------------------------------------------------------------------
MAX_ARRAY_SIZE: constant(uint256) = 1
REQUEST_CONFIRMATIONS: constant(uint16) = 3
NUM_WORDS: constant(uint32) = 1
MAX_NUMBER_OF_PLAYERS: constant(uint256) = 10000
EMPTY_BYTES: constant(Bytes[32]) = b"\x00"


# ------------------------------------------------------------------
#                            IMMUTABLES
# ------------------------------------------------------------------
CALLBACK_GAS_LIMIT: immutable(uint32)
VRF_COORDINATOR: public(immutable(VRFCoordinatorV2_5))
GAS_LANE: public(immutable(bytes32))
INTERVAL: immutable(uint256)
SUBSCRIPTION_ID: public(immutable(uint256))


# ------------------------------------------------------------------
#                        STORAGE VARIABLES
# ------------------------------------------------------------------
entrance_fee: public(uint256)
last_timestamp: public(uint256)
recent_winner: public(address)
players: public(DynArray[address, MAX_NUMBER_OF_PLAYERS])
raffle_state: public(RaffleState)


# ------------------------------------------------------------------
#                              EVENTS
# ------------------------------------------------------------------
event RaffleEntered:
    player: indexed(address)

event RequestedRaffleWinner:
    request_id: indexed(uint256)

event WinnerPicked:
    player: indexed(address)


# ------------------------------------------------------------------
#                           CONSTRUCTOR
# ------------------------------------------------------------------
@deploy
def __init__(subscription_id: uint256,
             gas_lane: bytes32,  # keyHash defined in interface
             interval: uint256,
             entrance_fee: uint256,
             callback_gas_limit: uint32,
             vrf_coordinator_v2_5: address
):
             ow.__init__()
             SUBSCRIPTION_ID = subscription_id
             GAS_LANE = gas_lane
             INTERVAL = interval  # interval in seconds
             CALLBACK_GAS_LIMIT = callback_gas_limit
             VRF_COORDINATOR = VRFCoordinatorV2_5(vrf_coordinator_v2_5)
             self.entrance_fee = entrance_fee
             self.raffle_state = RaffleState.OPEN
             self.last_timestamp = block.timestamp



# ------------------------------------------------------------------
#                            FUNCTIONS
# ------------------------------------------------------------------
@external
def set_fee(new_fee: uint256):
    ow._check_owner()
    self.entrance_fee = new_fee


@external
@payable
def enter_raffle():
    assert msg.value >= self.entrance_fee, "Not enough ETH, sent more!"
    assert self.raffle_state == RaffleState.OPEN, "Raffle: Has not finished"

    self.players.append(msg.sender)
    log RaffleEntered(player=msg.sender)


@external
def pick_winner():
    assert  self._is_ready_to_request(), "Raffle: Has not finished"
    self.raffle_state =  RaffleState.CALCULATING

    # request the random number
    request_id: uint256 = extcall VRF_COORDINATOR.requestRandomWords(
        GAS_LANE,
        SUBSCRIPTION_ID,
        REQUEST_CONFIRMATIONS,
        CALLBACK_GAS_LIMIT,
        NUM_WORDS,
        b""        # extraArgs for V2.5, calls v2.5 with empty extraArgs
    )
    
    log RequestedRaffleWinner(request_id=request_id)


@external
def rawFulfillRandomWords(
    requestId: uint256, randomWords: DynArray[uint256, MAX_ARRAY_SIZE]
):  

    assert (msg.sender == VRF_COORDINATOR.address
), "Only coordinator can fulfill"
    index_of_winner: uint256 = randomWords[0] % len(self.players) 
    recent_winner: address = self.players[index_of_winner]
    self.recent_winner = recent_winner

    self.players = []
    self.raffle_state = RaffleState.OPEN
    self.last_timestamp = block.timestamp
    log WinnerPicked(player=recent_winner)

    raw_call(recent_winner, b"", value=self.balance)
# ------------------------------------------------------------------
#                     VIEW AND PURE FUNCTIONS
# ------------------------------------------------------------------
@external
@view
def get_owner() -> address:
    return ow.owner


@external
@view
def getEntranceFee() -> uint256:
    return self.entrance_fee


@external
@view
def is_ready_to_request() -> bool:
    return self._is_ready_to_request()


@external
@view
def get_players() -> DynArray[address, MAX_NUMBER_OF_PLAYERS]:
    return self.players


@internal
@view
def _is_ready_to_request() -> bool:
    is_open: bool = RaffleState.OPEN == self.raffle_state
    time_passed: bool = (block.timestamp - self.last_timestamp) > INTERVAL
    has_players: bool = len(self.players) > 0 
    has_balance: bool = self.balance > 0
    raffle_over: bool = time_passed and is_open and has_balance and has_players
    return raffle_over

















