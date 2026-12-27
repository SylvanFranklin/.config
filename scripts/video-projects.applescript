-- Rebuild with osacompile -o "$HOME/Applications/Video Projects.app" video-projects.applescript
on run
    set movieTool to quoted form of ((POSIX path of (path to home folder)) & ".config/scripts/video_project.py")
    set newChoice to "New video…"
    try
        set titles to {newChoice}
        set existing to do shell script movieTool & " list"
        if existing is not "" then set titles to titles & paragraphs of existing
        set selectedTitle to newChoice
        try
            set activePath to do shell script movieTool & " where"
            set selectedTitle to do shell script "/usr/bin/basename " & quoted form of activePath
        end try
        activate
        set answer to choose from list titles with title "Video Projects" with prompt "Where should Isocast put your next recording?" default items {selectedTitle} OK button name "Select"
        if answer is false then return
        set projectTitle to item 1 of answer
        if projectTitle is newChoice then
            set projectTitle to text returned of (display dialog "What’s the video about? A few words will name the folder and the Blick project." default answer "" with title "New Video" buttons {"Cancel", "Create"} default button "Create" cancel button "Cancel")
            set action to " new -- "
        else
            set action to " use -- "
        end if
        set folderPath to do shell script movieTool & action & quoted form of projectTitle
        set projectTitle to do shell script "/usr/bin/basename " & quoted form of folderPath
        set noteText to "Movies › " & projectTitle & return & return & "Isocast puts new takes in Isocast - " & projectTitle & " until you select another video." & return & return & "Open the edit in Blick and press ⌘R to export to the top of the project folder."
        set choice to button returned of (display dialog noteText with title projectTitle buttons {"Done", "Show Folder", "Open Blick"} default button "Show Folder")
        if choice is "Show Folder" then do shell script "/usr/bin/open " & quoted form of folderPath
        if choice is "Open Blick" then do shell script movieTool & " edit -- " & quoted form of projectTitle
    on error problem number code
        if code is not -128 then display alert "Video Projects" message problem as warning
    end try
end run
