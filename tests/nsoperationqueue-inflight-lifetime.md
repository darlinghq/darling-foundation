# In-flight operations keep their queue alive

Build `nsoperationqueue-inflight-lifetime.m` as a non-ARC Objective-C
executable linked to Foundation and libdispatch, with assertions enabled.
An asynchronous operation (start returns while it is executing) is added to a
queue and the client drops both references. The operation must not be
deallocated while executing (previously `-[NSOperation dealloc]` trapped), and
after it finishes both operation and queue must be deallocated. Synchronous,
cancelled-before-start and waitUntilAllOperationsAreFinished cases are
included.

Expected marker: `PASS: in-flight operations keep their queue alive until finished`.
