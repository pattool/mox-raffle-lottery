# SPDX-License-Identifier: MIT
# @version 0.4.1

MAX_ARRAY_SIZE: constant(uint256) = 10
MAX_CONSUMERS: constant(uint256) = 100
MAX_REQUEST_WORDS: constant(uint32) = 500

BASE_FEE: immutable(uint96)
GAS_PRICE_LINK: immutable(uint96)
WEI_PER_UNIT_LINK: immutable(int256)

struct Subscription:
    balance: uint96 
    nativeBalance: uint96
    reqCount: uint64

struct SubscriptionConfig:
    owner: address 
    requestedOwner: address 
    consumers: DynArray[address, MAX_CONSUMERS]

struct ConsumerConfig:
    active: bool 
    nonce: uint64 
    pendingReqCount: uint64

struct RequestCommitment:
    blockNum: uint64
    subId: uint256
    callbackGasLimit: uint32
    numWords: uint32
    sender: address

struct SubscriptionIdUpgrade:
    keyHash: bytes32
    subId: uint256
    minimumRequestConfirmations: uint16
    callbackGasLimit: uint32
    numWords: uint32
    extraArgs: Bytes[64]

dummy_address: address
s_subscriptions: HashMap[uint256, Subscription]
s_subscriptionsConfig: HashMap[uint256, SubscriptionConfig]
s_consumers: HashMap[address, HashMap[uint256, ConsumerConfig]]
s_requests: HashMap[uint256, RequestCommitment]
s_nextRequestId: uint256
s_nextSubId: uint256
s_fallbackWeiPerUnitLink: int256

# Events for v2.5
event RandomWordsFulfilled:
    requestId: indexed(uint256)
    outputSeed: uint256
    subId: indexed(uint256)
    payment: uint96
    nativePayment: uint96
    success: bool

event RandomWordsRequested:
    keyHash: indexed(bytes32)
    requestId: uint256
    preSeed: uint256
    subId: indexed(uint256)
    minimumRequestConfirmations: uint16
    callbackGasLimit: uint32
    numWords: uint32
    extraArgs: Bytes[64]
    sender: indexed(address)

event SubscriptionCreated:
    subId: indexed(uint256)
    owner: address

event SubscriptionFunded:
    subId: indexed(uint256)
    oldBalance: uint96
    newBalance: uint96

event SubscriptionFundedWithNative:
    subId: indexed(uint256)
    oldNativeBalance: uint96
    newNativeBalance: uint96

event ConsumerAdded:
    subId: indexed(uint256)
    consumer: address

event ConsumerRemoved:
    subId: indexed(uint256)
    consumer: address

event SubscriptionOwnerTransferRequested:
    subId: indexed(uint256)
    from_owner: address
    to_owner: address

event SubscriptionOwnerTransferred:
    subId: indexed(uint256)
    from_owner: address
    to_owner: address

@deploy
def __init__(
    gas_price_link: uint96, 
    base_fee: uint96, 
    wei_per_unit_link: int256
):
    BASE_FEE = base_fee
    GAS_PRICE_LINK = gas_price_link
    WEI_PER_UNIT_LINK = wei_per_unit_link
    self.dummy_address = msg.sender
    self.s_nextRequestId = 1
    self.s_nextSubId = 1
    self.s_fallbackWeiPerUnitLink = wei_per_unit_link

@external
def fulfillRandomWords(requestId: uint256, consumer: address):
    """Returns an array of random numbers. In this mock contract, we ignore the requestId and consumer.

    Args:
        requestId (uint256): The request Id number
        consumer (address): The consumer address
    """
    # Default to 77 as a mocking example
    words: DynArray[uint256, MAX_ARRAY_SIZE] = [77]
    self._fulfillRandomWordsWithOverride(requestId, consumer, words)

@internal
def _fulfillRandomWordsWithOverride(
    requestId: uint256,
    consumer: address,
    words: DynArray[uint256, MAX_ARRAY_SIZE],
):
    """Returns an array of random numbers. In this mock contract, we ignore the requestId and consumer.

    Args:
        requestId (uint256): The request Id number
        consumer (address): The consumer address
        words (DynArray[uint256, MAX_ARRAY_SIZE]): The array of random numbers
    """
    call_data: Bytes[3236] = abi_encode(
        requestId,
        words,
        method_id=method_id("rawFulfillRandomWords(uint256,uint256[])"),
    )
    response: Bytes[32] = raw_call(consumer, call_data, max_outsize=32)
    
    # Get request commitment to find subId
    request_commitment: RequestCommitment = self.s_requests[requestId]
    sub_id: uint256 = request_commitment.subId
    
    log RandomWordsFulfilled(
        requestId=requestId,
        outputSeed=requestId,
        subId=sub_id,
        payment=0,
        nativePayment=0,
        success=True
    )

@internal
def _calculateRequestPrice(
    callback_gas_limit: uint32,
    num_words: uint32
) -> uint96:
    """Internal function to calculate the cost of a VRF request in LINK tokens"""
    base_cost: uint256 = convert(BASE_FEE, uint256)
    gas_cost: uint256 = convert(callback_gas_limit, uint256) * convert(GAS_PRICE_LINK, uint256)
    per_word_cost: uint256 = convert(num_words, uint256) * 1000000000000000  # 0.001 LINK per word
    
    total_cost: uint256 = base_cost + gas_cost + per_word_cost
    return convert(total_cost, uint96)

@internal
def _calculateRequestPriceNative(
    callback_gas_limit: uint32,
    num_words: uint32
) -> uint96:
    """Internal function to calculate the cost of a VRF request in native tokens"""
    link_cost: uint96 = self._calculateRequestPrice(callback_gas_limit, num_words)
    
    native_cost: int256 = convert(link_cost, int256) * self.s_fallbackWeiPerUnitLink // 10**18
    return convert(abs(native_cost), uint96)

@external
def requestRandomWords(
    key_hash: bytes32,
    sub_id: uint256,
    minimum_request_confirmations: uint16,
    callback_gas_limit: uint32,
    num_words: uint32,
    extraArgs: Bytes[1000]
) -> uint256:
    """Legacy v2.0 interface - calls v2.5 with empty extraArgs"""
    # Validate inputs
    assert num_words > 0 and num_words <= MAX_REQUEST_WORDS, "Invalid numWords"
    assert callback_gas_limit >= 2500, "Gas limit too low"
    
    # Generate request ID
    request_id: uint256 = self.s_nextRequestId
    self.s_nextRequestId += 1
    
    # Store request commitment
    self.s_requests[request_id] = RequestCommitment(
        blockNum=convert(block.number, uint64),
        subId=sub_id,
        callbackGasLimit=callback_gas_limit,
        numWords=num_words,
        sender=msg.sender
    )
    
    empty_extra_args: Bytes[64] = b""
    
    log RandomWordsRequested(
        keyHash=key_hash,
        requestId=request_id,
        preSeed=0,
        subId=sub_id,
        minimumRequestConfirmations=minimum_request_confirmations,
        callbackGasLimit=callback_gas_limit,
        numWords=num_words,
        extraArgs=empty_extra_args,
        sender=msg.sender,
    )
    return request_id

@external
def requestRandomWordsInSubIdUpgrade(req: SubscriptionIdUpgrade) -> uint256:
    """v2.5 interface with extraArgs support"""
    # Validate inputs
    assert req.numWords > 0 and req.numWords <= MAX_REQUEST_WORDS, "Invalid numWords"
    assert req.callbackGasLimit >= 2500, "Gas limit too low"
    
    # Generate request ID
    request_id: uint256 = self.s_nextRequestId
    self.s_nextRequestId += 1
    
    # Store request commitment
    self.s_requests[request_id] = RequestCommitment(
        blockNum=convert(block.number, uint64),
        subId=req.subId,
        callbackGasLimit=req.callbackGasLimit,
        numWords=req.numWords,
        sender=msg.sender
    )
    
    log RandomWordsRequested(
        keyHash=req.keyHash,
        requestId=request_id,
        preSeed=0,
        subId=req.subId,
        minimumRequestConfirmations=req.minimumRequestConfirmations,
        callbackGasLimit=req.callbackGasLimit,
        numWords=req.numWords,
        extraArgs=req.extraArgs,
        sender=msg.sender,
    )
    return request_id

@external
def fundSubscription(subId: uint256, amount: uint96):
    """Funds a subscription with LINK tokens.

    Args:
        subId (uint256): The subscription Id number
        amount (uint96): The amount to fund the subscription
    """
    old_balance: uint96 = self.s_subscriptions[subId].balance
    self.s_subscriptions[subId].balance += amount
    new_balance: uint96 = self.s_subscriptions[subId].balance
    
    log SubscriptionFunded(
        subId=subId,
        oldBalance=old_balance,
        newBalance=new_balance
    )

@external
@payable
def fundSubscriptionWithNative(subId: uint256):
    """Fund a subscription with native tokens (ETH)"""
    native_amount: uint96 = convert(msg.value, uint96)
    old_balance: uint96 = self.s_subscriptions[subId].nativeBalance
    self.s_subscriptions[subId].nativeBalance += native_amount
    new_balance: uint96 = self.s_subscriptions[subId].nativeBalance
    
    log SubscriptionFundedWithNative(
        subId=subId,
        oldNativeBalance=old_balance,
        newNativeBalance=new_balance
    )

@external
def addConsumer(subId: uint256, consumer: address):
    """Adds consumer to subscription.

    Args:
        subId (uint256): The subId
        consumer (address): Consumer / contract address that will be getting random numbers
    """
    # Check ownership
    config: SubscriptionConfig = self.s_subscriptionsConfig[subId]
    assert config.owner == msg.sender, "Not subscription owner"
    assert consumer != empty(address), "Invalid consumer address"
    
    # Check if consumer is already active
    consumer_config: ConsumerConfig = self.s_consumers[consumer][subId]
    if consumer_config.active:
        return
    
    # Update consumer config
    updated_config: ConsumerConfig = ConsumerConfig(
        active=True,
        nonce=consumer_config.nonce,
        pendingReqCount=consumer_config.pendingReqCount
    )
    self.s_consumers[consumer][subId] = updated_config
    
    # Add to subscription's consumer list
    self.s_subscriptionsConfig[subId].consumers.append(consumer)
    
    log ConsumerAdded(subId=subId, consumer=consumer)

@external
def removeConsumer(subId: uint256, consumer: address):
    """Removes consumer from subscription."""
    # Check ownership
    config: SubscriptionConfig = self.s_subscriptionsConfig[subId]
    assert config.owner == msg.sender, "Not subscription owner"
    
    # Deactivate consumer
    consumer_config: ConsumerConfig = self.s_consumers[consumer][subId]
    if not consumer_config.active:
        return
        
    updated_config: ConsumerConfig = ConsumerConfig(
        active=False,
        nonce=consumer_config.nonce,
        pendingReqCount=consumer_config.pendingReqCount
    )
    self.s_consumers[consumer][subId] = updated_config
    
    # Remove from subscription's consumer list
    consumers: DynArray[address, MAX_CONSUMERS] = self.s_subscriptionsConfig[subId].consumers
    new_consumers: DynArray[address, MAX_CONSUMERS] = []
    
    consumer_count: uint256 = len(consumers)
    for i: uint256 in range(MAX_CONSUMERS):
        if i >= consumer_count:
            break
        if consumers[i] != consumer:
            new_consumers.append(consumers[i])
    
    self.s_subscriptionsConfig[subId].consumers = new_consumers
    log ConsumerRemoved(subId=subId, consumer=consumer)

@external
def createSubscription() -> uint256:
    """Create a subscription."""
    sub_id: uint256 = self.s_nextSubId
    self.s_nextSubId += 1
    
    new_dyn_array: DynArray[address, MAX_CONSUMERS] = []
    
    self.s_subscriptionsConfig[sub_id] = SubscriptionConfig(
        owner=msg.sender,
        requestedOwner=empty(address),
        consumers=new_dyn_array
    )
    
    # Initialize subscription with zero balances
    self.s_subscriptions[sub_id] = Subscription(
        balance=0,
        nativeBalance=0,
        reqCount=0
    )
    
    log SubscriptionCreated(subId=sub_id, owner=msg.sender)
    return sub_id

@external
def requestSubscriptionOwnerTransfer(subId: uint256, newOwner: address):
    """Request to transfer subscription ownership."""
    config: SubscriptionConfig = self.s_subscriptionsConfig[subId]
    assert config.owner == msg.sender, "Not subscription owner"
    assert newOwner != empty(address), "Invalid new owner"
    
    self.s_subscriptionsConfig[subId].requestedOwner = newOwner
    log SubscriptionOwnerTransferRequested(
        subId=subId,
        from_owner=msg.sender,
        to_owner=newOwner
    )

@external
def acceptSubscriptionOwnerTransfer(subId: uint256):
    """Accept subscription ownership transfer."""
    config: SubscriptionConfig = self.s_subscriptionsConfig[subId]
    assert config.requestedOwner == msg.sender, "Not requested owner"
    
    old_owner: address = config.owner
    self.s_subscriptionsConfig[subId].owner = msg.sender
    self.s_subscriptionsConfig[subId].requestedOwner = empty(address)
    
    log SubscriptionOwnerTransferred(
        subId=subId,
        from_owner=old_owner,
        to_owner=msg.sender
    )

@external
@view
def getSubscription(subId: uint256) -> (uint96, uint96, uint64, address, DynArray[address, MAX_CONSUMERS]):
    """Get a subscription (v2.5 format with native balance)."""
    config: SubscriptionConfig = self.s_subscriptionsConfig[subId]
    sub: Subscription = self.s_subscriptions[subId]
    
    assert config.owner != empty(address), "Subscription does not exist"
    
    return (
        sub.balance,
        sub.nativeBalance,
        sub.reqCount,
        config.owner,
        config.consumers,
    )

@external
@view
def pendingRequestExists(subId: uint256) -> bool:
    """Check if there are pending requests for a subscription."""
    # In this mock, we'll return False for simplicity
    return False

@external
@view
def calculateRequestPrice(
    callback_gas_limit: uint32,
    num_words: uint32
) -> uint96:
    """Calculate the cost of a VRF request in LINK tokens (mock implementation)"""
    base_cost: uint256 = convert(BASE_FEE, uint256)
    gas_cost: uint256 = convert(callback_gas_limit, uint256) * convert(GAS_PRICE_LINK, uint256)
    per_word_cost: uint256 = convert(num_words, uint256) * 1000000000000000  # 0.001 LINK per word
    
    total_cost: uint256 = base_cost + gas_cost + per_word_cost
    return convert(total_cost, uint96)

@external
@view
def calculateRequestPriceNative(
    callback_gas_limit: uint32,
    num_words: uint32
) -> uint96:
    """Calculate the cost of a VRF request in native tokens (mock implementation)"""
    base_cost: uint256 = convert(BASE_FEE, uint256)
    gas_cost: uint256 = convert(callback_gas_limit, uint256) * convert(GAS_PRICE_LINK, uint256)
    per_word_cost: uint256 = convert(num_words, uint256) * 1000000000000000  # 0.001 LINK per word
    
    link_cost: uint256 = base_cost + gas_cost + per_word_cost
    native_cost: int256 = convert(link_cost, int256) * self.s_fallbackWeiPerUnitLink // 10**18
    return convert(abs(native_cost), uint96)

@external
@view
def getRequestConfig() -> (uint16, uint32, DynArray[bytes32, 10]):
    """Get request configuration (mock implementation)"""
    key_hashes: DynArray[bytes32, 10] = [0x0000000000000000000000000000000000000000000000000000000000000000]
    return (3, 2500000, key_hashes)

@external
@view
def typeAndVersion() -> String[32]:
    """Returns the type and version of this contract"""
    return "VRF Coordinator V2.5 Mock"

@external 
@view
def LINK() -> address:
    """Returns mock LINK token address"""
    return self.dummy_address

@external
@view
def LINK_NATIVE_FEED() -> address:
    """Returns mock LINK/Native price feed address"""
    return self.dummy_address