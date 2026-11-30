(tool test-tool "Test tool to demonstrate workflow by sending message to the user" (message))

(= (test-tool $message)
   (send $message))
