import Foundation

let delegate = HelperService()
let l = NSXPCListener.service()
l.delegate = delegate
l.resume()
