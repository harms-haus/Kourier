#pragma once

/// Takes the names of files out of what Qt prints from now on. A name or a folder can say a lot about a
/// person, and the log is not private. The rest of each message stays.
void hideFileNamesInLog();
