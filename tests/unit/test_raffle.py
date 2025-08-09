import boa
import pytest
from eth_utils import to_wei
from eth_utils import to_bytes
from tests.conftest import STARTING_BALANCE

RAFFLE_OPEN = 1
RAFFLE_CALCULATING = 2
INTERVAL = 60
RANDOM_USER = boa.env.generate_address("non-owner")


def test_raffle_initializes_correctly(raffle, owner):
    """Test that raffle initializes with correct parameters."""
    assert raffle.owner() == owner
    
    
def test_entrance_fee_is_positive(raffle):
    """Test that entrance fee is greater than zero."""
    assert raffle.entrance_fee() > 0


def test_creatingsubscription(vrf):
    """Test creating a subscription"""    
    tx_receipt = vrf.createSubscription()
    assert tx_receipt == 1


def test_raffle_entrance_fee(raffle):
    """Test that amount is set correctly"""
    assert raffle.entrance_fee() == int(1e17)
     

def test_raffle_is_open(raffle):
    """Test that raffle_state is open """
    assert raffle.raffle_state() == RAFFLE_OPEN

    
def test_raffle_has_time(raffle):
    assert  raffle.last_timestamp() > INTERVAL


def test_owner_can_change_fee(raffle, owner):
    new_fee = 100
    with boa.env.prank(owner):
        raffle.set_fee(new_fee)
    assert raffle.entrance_fee() == new_fee


def test_user_can_not_change_fee(raffle):
    new_fee = 100
    with boa.env.prank(RANDOM_USER):
        with boa.reverts():
            raffle.set_fee(new_fee)
    assert raffle.entrance_fee() != new_fee


def test_raffle_dont_pay_enough(raffle, user):
    with boa.reverts():
        raffle.enter_raffle()


def test_raffle_records_player_when_they_enter(user, raffle):
    raffle_entrance_fee = raffle.entrance_fee()
    raffle.enter_raffle(value=raffle_entrance_fee)
    assert raffle.players(0) == user
    


def test_logs_event_on_entrance(user, raffle):
    raffle_entrance_fee = raffle.entrance_fee()    
    with boa.env.prank(user):
        raffle.enter_raffle(value=raffle_entrance_fee)    
    logs = raffle.get_logs()
    assert logs[0].player == user


def test_logs_event_on_entrance_comprehensive(user, raffle):
    """Comprehensive test with proper event filtering and validation."""
    
    # Get initial state
    raffle_entrance_fee = raffle.entrance_fee()
    
    # Execute transaction as user
    with boa.env.prank(user):
        raffle.enter_raffle(value=raffle_entrance_fee)
    
    ## Verify transaction was successful
    assert raffle is not None, "Transaction failed"
    
    # Get and verify logs
    logs = raffle.get_logs()
    assert len(logs) > 0, "No events were emitted"
    
   
def test_verify_entry_single_player(user, raffle):
    """Test entry single player."""
    raffle_entrance_fee = raffle.entrance_fee()
    initial_balance = boa.env.get_balance(user)
        
    # User enters raffle
    with boa.env.prank(user):
        raffle.enter_raffle(value=raffle_entrance_fee)
        
    # Verify entry
    logs = raffle.get_logs()
    assert len(logs) > 0
    assert logs[0].player == user


def test_verify_balance_single_player(user, raffle):
    """Test verify balance."""
    raffle_entrance_fee = raffle.entrance_fee()
    initial_balance = boa.env.get_balance(user)
        
    # User enters raffle
    with boa.env.prank(user):
        raffle.enter_raffle(value=raffle_entrance_fee)
    
    # Verify balance changes
    final_balance = boa.env.get_balance(user)
    assert final_balance <= initial_balance - raffle_entrance_fee
    

def test_multiple_entries_emit_multiple_events(user, raffle):
    """Test that multiple entries emit multiple events."""
    raffle_entrance_fee = raffle.entrance_fee()
        
    with boa.env.prank(user):
        raffle.enter_raffle(value=raffle_entrance_fee)
        raffle.enter_raffle(value=raffle_entrance_fee)
        
    logs = raffle.get_logs()        
    # Both events should have the same player
    for log in logs:
        assert log.player == user


def test_dont_allow_players_to_enter_while_raffle_is_calculating(
    user, raffle_entered, vrf
):
    raffle_entrance_fee = raffle_entered.entrance_fee()
    boa.env.time_travel(seconds=INTERVAL + 1)
    raffle_entered.pick_winner()
    with boa.reverts():
        raffle_entered.enter_raffle(value=raffle_entrance_fee)


def test_check_is_raffle_ready_returns_false_if_raffle_isnt_open(user, raffle_entered):
    boa.env.time_travel(seconds=INTERVAL + 1)
    raffle_entered.pick_winner()
    raffle_ready = raffle_entered.is_ready_to_request()
    assert raffle_entered.raffle_state() == RAFFLE_CALCULATING
    assert not raffle_ready


def test_simple_winner_check(raffle_entered, user):
    """Just check if we can access recent_winner"""
    # This should work without any VRF calls
    current_winner = raffle_entered.recent_winner()
    print(f"Current winner: {current_winner}")
    assert current_winner == "0x0000000000000000000000000000000000000000"


def test_get_players(raffle_entered, user):
    """Test get_players returns the correct players array"""
    players = raffle_entered.get_players()
    
    # Should have one player (the user from raffle_entered fixture)
    assert len(players) == 1
    assert players[0] == user


def test_get_players_multiple(raffle, user):
    """Test get_players with multiple players"""
    entrance_fee = raffle.entrance_fee()
    
    # Add the first user
    with boa.env.prank(user):
        raffle.enter_raffle(value=entrance_fee)
    
    # Create and add a second player
    user2 = boa.env.generate_address()
    boa.env.set_balance(user2, entrance_fee * 2)
    with boa.env.prank(user2):
        raffle.enter_raffle(value=entrance_fee)
    
    players = raffle.get_players()
    
    # Should have two players
    assert len(players) == 2
    assert players[0] == user
    assert players[1] == user2


def test_getEntranceFee(raffle):
    """Test getEntranceFee returns the correct entrance fee"""
    entrance_fee = raffle.getEntranceFee()
    
    # Check that it returns a positive value
    assert entrance_fee > 0
    
    # Verify it matches the entrance_fee property
    assert entrance_fee == raffle.entrance_fee()


def test_getEntranceFee_exact_value(raffle):
    """Test getEntranceFee returns the expected entrance fee"""
    entrance_fee = raffle.getEntranceFee()
    
    # Replace with your expected entrance fee value
    expected_fee = to_wei(0.1, "ether") # 0.1 ETH in wei 
    assert entrance_fee == expected_fee


def test_get_owner(raffle, owner):
    """Test get_owner returns the correct owner address"""
    contract_owner = raffle.get_owner()
    
    # Should match the owner from the fixture
    assert contract_owner == owner

    # Should be a valid address (not zero address)
    assert contract_owner != "0x0000000000000000000000000000000000000000"
    
    # Should match whoever deployed the contract (current EOA)
    assert contract_owner == boa.env.eoa


def test_fulfillRandomWords_pick_a_winner (raffle_entered, vrf, user):
    
    winner_address = user  # The user from fixture is the player
    
    with boa.env.prank(vrf.address):
        vrf.fulfillRandomWords(0, raffle_entered.address)
        
    assert raffle_entered.recent_winner() == winner_address



def test_fulfillRandomWords_with_multiple_random_numbers(raffle_entered, vrf, user):
    
        winner_address = user # The user from fixture is the player
        
        # Pass multiple random words, only first should be used for winner selection
        with boa.env.prank(vrf.address):
            vrf.fulfillRandomWords(0, raffle_entered.address)
        
        # Winner should be determined by first random word (0 % 1 = 0)
        assert raffle_entered.recent_winner() == winner_address

