the state machine's rules should never be violated

INACTIVE_SUBDIVIDED parcel should never be able to leave this state

a parcel owner can not rent his own parcel.
a parcel owner can not buy his own parcel.
a parcel owner can not make a rentalProposal on his own parcel
a parcel owner can not make a unsolicitedOffer on his own parcel

only the tenant can change these properties during an active rental      
          string url;
        string mediaUrl;
        string name;
        string description;

during an active rental the owner can not change these
        string url;
        string mediaUrl;
        string name;
        string description;
only in active available and in active listed

the owner can only accept a rental proposal in active available 
only the tenant of a parcel can cancel their rental when it is ACTIVE_RENTED but before expiration

anyone can cancel a rental when it is in  ACTIVE_RENTED but after expiration



ok looking at the column makes me realise we have some things that should change in the code , so I will tell you which changes we should make and then you double check them to make sure the code actually does have the defficiency I am describing if valid you keep it in memory.