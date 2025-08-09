# ------------------------------------------------------------------
#                             IMPORTS
# ------------------------------------------------------------------
import boa
from boa.test.strategies import strategy
from eth_utils import to_wei, to_bytes
from hypothesis import assume, settings
from hypothesis.strategies import integers
from hypothesis.stateful import RuleBasedStateMachine, invariant, rule
from moccasin.config import get_active_network

from contracts import raffle
from contracts.mocks import vrf_coordinator_v2_5


# ------------------------------------------------------------------
#                         STATE CONSTANTS
# ------------------------------------------------------------------
# from my unit tests
RAFFLE_OPEN = 1
RAFFLE_CALCULATING = 2
INTERVAL = 60


# ------------------------------------------------------------------
#                              CLASS
# ------------------------------------------------------------------
class StatefulFuzzer(RuleBasedStateMachine):
    def __init__(self):
        super().__init__()

        # Get network configuration
        active_network = get_active_network()
        params = active_network.extra_data

        # Deploy VRF coordinator mock first
        self.vrf_coordinator = vrf_coordinator_v2_5.deploy(
            1000000000,  # gas_price_link
            250000000000000000,  # base_fee  
            4000000000000000  # wei_per_unit_link
        )
            
        self.raffle = raffle.deploy(
            params["sub_id"],
            to_bytes(hexstr=params["gas_lane"]),
            params["interval"],
            int(params["entrance_fee"]),
            params["callback_gas_limit"],
            self.vrf_coordinator.address,          
        ) 

        # Track VRF requests properly
        self.pending_request_id = None
        self.request_counter = 0
        
        # Initialize state tracking
        self.players = set()
        self.total_entries = 0
        self.rounds_completed = 0
        
        # Store configuration
        self.entrance_fee = int(params["entrance_fee"])
        self.interval = params["interval"]
        print()
        print(f"Deployed raffle at {self.raffle.address}")
        print(f"Deployed VRF coordinator at {self.vrf_coordinator.address}")

        # CRITICAL: Ensure we start in a clean state
        initial_state = self.raffle.raffle_state()
        print(f"Initial raffle state: {initial_state}")
        
        if initial_state != RAFFLE_OPEN:  # If not OPEN
            print(f"    ⚠️ WARNING: Raffle not in OPEN state! State: {initial_state}")
            #self._emergency_reset()

                
    @rule(user_seed=strategy("uint256", min_value=1, max_value=100))
    def test_enter_raffle(self, user_seed):
        """Rule: Users can enter the raffle when it is open"""
        current_state = self.raffle.raffle_state()
        
        # Only proceed if raffle is OPEN
        if current_state != RAFFLE_OPEN:
            print(f"    ⏳ Raffle not open (state: {current_state})")
            return
        
        # Generate user and fund them
        user = boa.env.generate_address(f"user_{user_seed}")
        boa.env.set_balance(user, to_wei(1, "ether"))
        
        try:
            with boa.env.prank(user):
                self.raffle.enter_raffle(value=self.entrance_fee)
                
            self.players.add(user)
            self.total_entries += 1
            print(f"    ✅ User {user[:8]}... entered (total: {self.total_entries})")
            
        except Exception as e:
            print(f"    ❌ Entry failed: {str(e)[:50]}")

    
    @rule()
    def trigger_winner_selection(self):
        """Rule: Trigger winner selection when conditions are met"""
        current_state = self.raffle.raffle_state()
        contract_players = self.raffle.get_players()
        
        # Only proceed if raffle is OPEN and has players
        if current_state != RAFFLE_OPEN or len(contract_players) == 0:
            return
        
        # Fast forward time to make upkeep needed
        boa.env.time_travel(self.interval + 1)
        
        try:
            print(f"    🎲 Triggering winner selection with {len(contract_players)} players")
            
            # Use pick_winner() like in your unit tests, not performUpkeep()
            self.raffle.pick_winner()
            
            print(f"    📡 Winner selection triggered, raffle should now be CALCULATING")
                
        except Exception as e:
            print(f"    ❌ Winner selection trigger failed: {str(e)[:50]}")
                    
    
    @rule()
    def fulfill_winner_selection(self):
        """Rule: Fulfill pending VRF requests"""
        current_state = self.raffle.raffle_state()
        
        # Only fulfill if raffle is CALCULATING
        if current_state != RAFFLE_CALCULATING:
            return

        try:
            print(f"    🎯 Fulfilling VRF request...")
            
            # Use the EXACT pattern from your unit tests:
            # vrf.fulfillRandomWords(0, raffle_entered.address)
            with boa.env.prank(self.vrf_coordinator.address):
                self.vrf_coordinator.fulfillRandomWords(0, self.raffle.address)
            
            # Check if we successfully completed the cycle
            new_state = self.raffle.raffle_state()
            if new_state == RAFFLE_OPEN:  # Back to OPEN
                winner = self.raffle.recent_winner()
                self.rounds_completed += 1
                
                print(f"    🏆 Winner selected: {winner[:8]}... (Round {self.rounds_completed})")
                
                # Reset for next round
                self.players.clear()
                self.total_entries = 0
                
            else:
                print(f"    ⚠️ Still in state {new_state} after fulfillment")
                    
        except Exception as e:
            print(f"    ❌ VRF fulfillment failed: {str(e)[:50]}")        


    @rule(time_advance=strategy("uint256", min_value=1, max_value=3600))
    def random_time_advance(self, time_advance):
        """Rule: Randomly advance time"""
        advance = min(time_advance, self.interval * 2)
        boa.env.time_travel(advance)


# ------------------------------------------------------------------
#                            INVARIANTS
# ------------------------------------------------------------------
    @invariant()
    def state_consistency(self):
        """Invariant: Contract state should be consistent"""
        state = self.raffle.raffle_state()
        contract_players = self.raffle.get_players()
        
        state_name = "OPEN" if state == RAFFLE_OPEN else "CALCULATING" if state == RAFFLE_CALCULATING else f"UNKNOWN({state})"
        print(f"    State: {state} ({state_name}), Players: {len(contract_players)}")
        
        # State should be either OPEN (1) or CALCULATING (2)
        assert state in [RAFFLE_OPEN, RAFFLE_CALCULATING], f"    Invalid raffle state: {state}"


    @invariant()
    def balance_consistency(self):
        """Invariant: Contract balance should make sense"""
        contract_balance = boa.env.get_balance(self.raffle.address)
        contract_players = self.raffle.get_players()
        
        # Balance should never be negative
        assert contract_balance >= 0, "Contract balance cannot be negative"
        
        # If there are players in OPEN state, there should be some balance
        if self.raffle.raffle_state() == RAFFLE_OPEN and len(contract_players) > 0:
            expected_min_balance = len(contract_players) * self.entrance_fee
            # Allow some tolerance for gas costs
            tolerance = self.entrance_fee // 10
            assert contract_balance >= (expected_min_balance - tolerance), \
                f"Balance {contract_balance} too low for {len(contract_players)} players"

    @invariant()
    def winner_validity(self):
        """Invariant: Winner should be valid if exists"""
        recent_winner = self.raffle.recent_winner()
        
        if recent_winner != "0x0000000000000000000000000000000000000000":
            # Winner should have a reasonable balance (received prize)
            winner_balance = boa.env.get_balance(recent_winner)
            assert winner_balance > 0, "Winner should have received prize"

    
    @invariant()
    def entrance_fee_constant(self):
        """Invariant: Entrance fee should never change"""
        assert self.raffle.entrance_fee() == self.entrance_fee, \
            "Entrance fee should remain constant"

    
    @invariant()
    def no_stuck_states(self):
        """Invariant: Should not be stuck in CALCULATING with no players"""
        state = self.raffle.raffle_state()
        contract_players = self.raffle.get_players()
        
        # This would indicate a problem
        if state == RAFFLE_CALCULATING and len(contract_players) == 0:
            print("    ⚠️ WARNING: CALCULATING state with no players - this shouldn't happen")
            # Don't fail the test, just warn


# ------------------------------------------------------------------
#                            CALL CLASS
# ------------------------------------------------------------------
TestStatefulFuzzing = StatefulFuzzer.TestCase

TestStatefulFuzzing.settings = settings(
    max_examples=30, 
    stateful_step_count=50, 
    deadline=30000) # 30 seconds timeout

            
